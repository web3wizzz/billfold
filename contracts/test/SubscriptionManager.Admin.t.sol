// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {SubscriptionManager} from "../SubscriptionManager.sol";
import {SubscriptionManagerTestBase} from "./SubscriptionManager.Base.t.sol";

contract SubscriptionManagerAdminTest is SubscriptionManagerTestBase {
    // ---------- constructor ----------

    function test_ConstructorSetsOwnerAndAllowlist() public view {
        assertEq(sm.owner(), owner);
        assertTrue(sm.isTokenAllowed(address(usdc)));
        assertFalse(sm.isTokenAllowed(address(notAllowed)));
        assertEq(sm.MIN_INTERVAL(), 60);
        assertEq(sm.MAX_INTERVAL(), 365 days);
    }

    function test_ConstructorRejectsZeroAndEoaTokens() public {
        address[] memory toks = new address[](1);
        toks[0] = address(0);
        vm.expectRevert(abi.encodeWithSelector(SubscriptionManager.InvalidToken.selector, address(0)));
        new SubscriptionManager(owner, toks);

        toks[0] = alice;
        vm.expectRevert(abi.encodeWithSelector(SubscriptionManager.InvalidToken.selector, alice));
        new SubscriptionManager(owner, toks);
    }

    // ---------- createPlan ----------

    function test_CreatePlanStoresTermsAndEmits() public {
        vm.expectEmit(true, true, false, true, address(sm));
        emit SubscriptionManager.PlanCreated(2, bob, address(usdc), 5e6, 1 days);
        vm.prank(bob);
        uint256 pid = sm.createPlan(address(usdc), 5e6, 1 days);
        assertEq(pid, 2);
        assertEq(sm.planCount(), 2);
        SubscriptionManager.Plan memory p = sm.getPlan(pid);
        assertEq(p.merchant, bob);
        assertEq(p.token, address(usdc));
        assertEq(p.amount, 5e6);
        assertEq(p.interval, 1 days);
        assertFalse(p.paused);
    }

    function test_CreatePlanRejectsNonAllowlistedToken() public {
        vm.prank(merchant);
        vm.expectRevert(abi.encodeWithSelector(SubscriptionManager.TokenNotAllowed.selector, address(notAllowed)));
        sm.createPlan(address(notAllowed), AMOUNT, INTERVAL);
    }

    function test_CreatePlanRejectsZeroAmount() public {
        vm.prank(merchant);
        vm.expectRevert(SubscriptionManager.InvalidAmount.selector);
        sm.createPlan(address(usdc), 0, INTERVAL);
    }

    function test_CreatePlanIntervalBounds() public {
        vm.startPrank(merchant);
        vm.expectRevert(abi.encodeWithSelector(SubscriptionManager.InvalidInterval.selector, uint32(59)));
        sm.createPlan(address(usdc), AMOUNT, 59);
        vm.expectRevert(abi.encodeWithSelector(SubscriptionManager.InvalidInterval.selector, uint32(0)));
        sm.createPlan(address(usdc), AMOUNT, 0);
        vm.expectRevert(abi.encodeWithSelector(SubscriptionManager.InvalidInterval.selector, uint32(365 days + 1)));
        sm.createPlan(address(usdc), AMOUNT, uint32(365 days + 1));
        uint256 lo = sm.createPlan(address(usdc), AMOUNT, 60);
        uint256 hi = sm.createPlan(address(usdc), AMOUNT, uint32(365 days));
        vm.stopPrank();
        assertEq(sm.getPlan(lo).interval, 60);
        assertEq(sm.getPlan(hi).interval, 365 days);
    }

    // ---------- plan pause ----------

    function test_MerchantCanPauseAndUnpausePlan() public {
        vm.expectEmit(true, false, false, true, address(sm));
        emit SubscriptionManager.PlanPausedSet(planId, true);
        vm.prank(merchant);
        sm.setPlanPaused(planId, true);
        assertTrue(sm.getPlan(planId).paused);

        vm.prank(merchant);
        sm.setPlanPaused(planId, false);
        assertFalse(sm.getPlan(planId).paused);
        _subscribe(alice, planId); // works again
    }

    function test_OnlyMerchantCanPausePlan() public {
        address[3] memory others = [alice, owner, address(this)];
        for (uint256 i; i < others.length; ++i) {
            vm.prank(others[i]);
            vm.expectRevert(SubscriptionManager.NotPlanMerchant.selector);
            sm.setPlanPaused(planId, true);
        }
        assertFalse(sm.getPlan(planId).paused);
    }

    function test_SetPlanPausedUnknownPlanReverts() public {
        vm.prank(merchant);
        vm.expectRevert(abi.encodeWithSelector(SubscriptionManager.PlanNotFound.selector, uint256(77)));
        sm.setPlanPaused(77, true);
    }

    function test_PausedPlanBlocksSubscribeAndCharge() public {
        uint256 subId = _subscribe(alice, planId);
        vm.prank(merchant);
        sm.setPlanPaused(planId, true);

        vm.prank(bob);
        vm.expectRevert(SubscriptionManager.PlanIsPaused.selector);
        sm.subscribe(planId);

        vm.expectRevert(SubscriptionManager.PlanIsPaused.selector);
        sm.charge(subId);
        assertFalse(sm.isDue(subId));

        // batch skips silently, charges nothing
        uint256[] memory ids = new uint256[](1);
        ids[0] = subId;
        assertEq(sm.chargeBatch(ids), 0);
        assertEq(usdc.balanceOf(merchant), 0);
    }

    // ---------- subscribe ----------

    function test_SubscribeStoresStateAndEmits() public {
        vm.expectEmit(true, true, true, true, address(sm));
        emit SubscriptionManager.Subscribed(1, planId, alice, uint64(block.timestamp));
        uint256 subId = _subscribe(alice, planId);
        assertEq(subId, 1);
        assertEq(sm.subscriptionCount(), 1);
        SubscriptionManager.Subscription memory s = sm.getSubscription(subId);
        assertEq(s.planId, planId);
        assertEq(s.subscriber, alice);
        assertEq(s.nextChargeAt, uint64(block.timestamp));
        assertEq(s.lastChargedAt, 0);
        assertTrue(s.active);
        assertEq(usdc.balanceOf(alice), 1_000e6); // no funds moved on subscribe
    }

    function test_DuplicateActiveSubscriptionReverts() public {
        uint256 subId = _subscribe(alice, planId);
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(SubscriptionManager.AlreadySubscribed.selector, subId));
        sm.subscribe(planId);
    }

    function test_ResubscribeAfterCancelWorks() public {
        uint256 first = _subscribe(alice, planId);
        vm.prank(alice);
        sm.cancel(first);
        uint256 second = _subscribe(alice, planId);
        assertEq(second, first + 1);
        assertEq(sm.subscriptionOf(alice, planId), second);
        assertFalse(sm.getSubscription(first).active);
        assertTrue(sm.charge(second));
        // the old id stays dead
        vm.expectRevert(SubscriptionManager.SubscriptionNotActive.selector);
        sm.charge(first);
    }

    function test_SubscribeUnknownPlanReverts() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(SubscriptionManager.PlanNotFound.selector, uint256(99)));
        sm.subscribe(99);
    }

    function test_SameUserCanSubscribeToDifferentPlans() public {
        uint256 p2 = _plan(address(usdc), 1e6, 1 days);
        uint256 s1 = _subscribe(alice, planId);
        uint256 s2 = _subscribe(alice, p2);
        assertTrue(s1 != s2);
    }

    // ---------- cancel ----------

    function test_SubscriberCanCancelAndEmits() public {
        uint256 subId = _subscribe(alice, planId);
        vm.expectEmit(true, true, true, true, address(sm));
        emit SubscriptionManager.Cancelled(subId, planId, alice);
        vm.prank(alice);
        sm.cancel(subId);
        assertFalse(sm.getSubscription(subId).active);
    }

    function test_NonSubscriberCannotCancel() public {
        uint256 subId = _subscribe(alice, planId);
        address[3] memory others = [bob, merchant, owner];
        for (uint256 i; i < others.length; ++i) {
            vm.prank(others[i]);
            vm.expectRevert(SubscriptionManager.NotSubscriber.selector);
            sm.cancel(subId);
        }
        assertTrue(sm.getSubscription(subId).active);
    }

    function test_CancelTwiceOrUnknownReverts() public {
        uint256 subId = _subscribe(alice, planId);
        vm.startPrank(alice);
        sm.cancel(subId);
        vm.expectRevert(SubscriptionManager.SubscriptionNotActive.selector);
        sm.cancel(subId);
        vm.expectRevert(SubscriptionManager.SubscriptionNotActive.selector);
        sm.cancel(4242);
        vm.stopPrank();
    }

    function test_SubscriberCanCancelWhenPlanAndProtocolPaused() public {
        uint256 subId = _subscribe(alice, planId);
        vm.prank(merchant);
        sm.setPlanPaused(planId, true);
        vm.prank(owner);
        sm.pause();

        vm.prank(alice);
        sm.cancel(subId);
        assertFalse(sm.getSubscription(subId).active);
        assertEq(sm.subscriptionOf(alice, planId), 0);
    }

    // ---------- protocol pause / ownership ----------

    function test_OwnerPauseBlocksChargeSubscribeCreatePlanButNotCancel() public {
        uint256 subId = _subscribe(alice, planId);
        vm.prank(owner);
        sm.pause();
        assertTrue(sm.paused());

        vm.expectRevert(Pausable.EnforcedPause.selector);
        sm.charge(subId);

        uint256[] memory ids = new uint256[](1);
        ids[0] = subId;
        vm.expectRevert(Pausable.EnforcedPause.selector);
        sm.chargeBatch(ids);

        vm.prank(bob);
        vm.expectRevert(Pausable.EnforcedPause.selector);
        sm.subscribe(planId);

        vm.prank(merchant);
        vm.expectRevert(Pausable.EnforcedPause.selector);
        sm.createPlan(address(usdc), AMOUNT, INTERVAL);

        assertFalse(sm.isDue(subId));

        vm.prank(alice);
        sm.cancel(subId); // still works
        assertFalse(sm.getSubscription(subId).active);

        vm.prank(owner);
        sm.unpause();
        assertFalse(sm.paused());
        _subscribe(bob, planId);
    }

    function test_NonOwnerCannotPauseOrUnpause() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, alice));
        sm.pause();
        vm.prank(owner);
        sm.pause();
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, alice));
        sm.unpause();
    }

    function test_RenounceOwnershipReverts() public {
        vm.prank(owner);
        vm.expectRevert(SubscriptionManager.OwnershipRenunciationDisabled.selector);
        sm.renounceOwnership();
        assertEq(sm.owner(), owner);

        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, alice));
        sm.renounceOwnership();
    }

    function test_OwnershipTransferIsTwoStep() public {
        vm.prank(owner);
        sm.transferOwnership(alice);
        assertEq(sm.owner(), owner);
        vm.prank(alice);
        sm.acceptOwnership();
        assertEq(sm.owner(), alice);
    }

    // ---------- immutability of terms ----------

    function test_PlanTermsNeverChangeAndChargeMatchesPlanAmount() public {
        SubscriptionManager.Plan memory before_ = sm.getPlan(planId);
        uint256 subId = _subscribe(alice, planId);

        // merchant (and others) create other plans with different terms
        _plan(address(usdc), 99e6, 1 days);
        _plan(address(usdc), 1, 60);
        vm.prank(bob);
        sm.createPlan(address(usdc), 500e6, 7 days);
        vm.prank(merchant);
        sm.setPlanPaused(planId, true);
        vm.prank(merchant);
        sm.setPlanPaused(planId, false);

        SubscriptionManager.Plan memory after_ = sm.getPlan(planId);
        assertEq(after_.amount, before_.amount);
        assertEq(after_.interval, before_.interval);
        assertEq(after_.token, before_.token);
        assertEq(after_.merchant, before_.merchant);

        uint256 aliceBefore = usdc.balanceOf(alice);
        sm.charge(subId);
        assertEq(aliceBefore - usdc.balanceOf(alice), AMOUNT);
        assertEq(usdc.balanceOf(merchant), AMOUNT);
        assertEq(_nextChargeAt(subId), uint64(block.timestamp + INTERVAL));
    }

    function test_NoPlanMutationFunctionExists() public {
        bytes4[4] memory sels = [
            bytes4(keccak256("setPlanAmount(uint256,uint96)")),
            bytes4(keccak256("setPlanInterval(uint256,uint32)")),
            bytes4(keccak256("updatePlan(uint256,uint96,uint32)")),
            bytes4(keccak256("setPlanToken(uint256,address)"))
        ];
        for (uint256 i; i < sels.length; ++i) {
            vm.prank(merchant);
            (bool ok,) = address(sm).call(abi.encodeWithSelector(sels[i], planId, uint96(1), uint32(60)));
            assertFalse(ok);
        }
    }

    // ---------- reentrancy ----------

    function _evilSetup() internal returns (uint256 eplan, uint256 subId) {
        eplan = _plan(address(evil), AMOUNT, INTERVAL);
        subId = _subscribe(alice, eplan);
    }

    function test_ReentrantChargeIsBlocked() public {
        (, uint256 subId) = _evilSetup();
        evil.arm(address(sm), abi.encodeCall(SubscriptionManager.charge, (subId)));

        assertTrue(sm.charge(subId));

        assertTrue(evil.attempted());
        assertFalse(evil.reentrySucceeded());
        assertEq(bytes4(evil.reentryReturn()), ReentrancyGuard.ReentrancyGuardReentrantCall.selector);
        assertEq(evil.balanceOf(merchant), AMOUNT); // charged exactly once
        assertEq(evil.balanceOf(alice), 1_000e6 - AMOUNT);
    }

    function test_ReentrantChargeBatchIsBlocked() public {
        (, uint256 subId) = _evilSetup();
        uint256[] memory ids = new uint256[](1);
        ids[0] = subId;
        evil.arm(address(sm), abi.encodeCall(SubscriptionManager.chargeBatch, (ids)));

        assertTrue(sm.charge(subId));

        assertTrue(evil.attempted());
        assertFalse(evil.reentrySucceeded());
        assertEq(bytes4(evil.reentryReturn()), ReentrancyGuard.ReentrancyGuardReentrantCall.selector);
        assertEq(evil.balanceOf(merchant), AMOUNT);
    }

    function test_ReentrantChargeFromBatchIsBlocked() public {
        (, uint256 subId) = _evilSetup();
        uint256[] memory ids = new uint256[](1);
        ids[0] = subId;
        evil.arm(address(sm), abi.encodeCall(SubscriptionManager.charge, (subId)));

        assertEq(sm.chargeBatch(ids), 1);

        assertFalse(evil.reentrySucceeded());
        assertEq(bytes4(evil.reentryReturn()), ReentrancyGuard.ReentrancyGuardReentrantCall.selector);
        assertEq(evil.balanceOf(merchant), AMOUNT);
    }

    function test_ReentrantCancelByTokenIsHarmless() public {
        (, uint256 subId) = _evilSetup();
        evil.arm(address(sm), abi.encodeCall(SubscriptionManager.cancel, (subId)));

        assertTrue(sm.charge(subId));

        // token is not the subscriber -> rejected; charge unaffected, subscription intact
        assertTrue(evil.attempted());
        assertFalse(evil.reentrySucceeded());
        assertEq(bytes4(evil.reentryReturn()), SubscriptionManager.NotSubscriber.selector);
        assertTrue(sm.getSubscription(subId).active);
        assertEq(evil.balanceOf(merchant), AMOUNT);
    }
}
