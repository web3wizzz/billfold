// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {SubscriptionManager} from "../SubscriptionManager.sol";
import {SubscriptionManagerTestBase} from "./SubscriptionManager.Base.t.sol";

contract SubscriptionManagerChargeTest is SubscriptionManagerTestBase {
    // ---------- double / early charge ----------

    function test_DoubleChargeInSameIntervalReverts() public {
        uint256 subId = _subscribe(alice, planId);
        assertTrue(sm.charge(subId));
        uint64 next = _nextChargeAt(subId);
        vm.expectRevert(abi.encodeWithSelector(SubscriptionManager.NotDueYet.selector, next));
        sm.charge(subId);
        assertEq(usdc.balanceOf(merchant), AMOUNT);
    }

    function test_EarlyChargeBlockedThenAllowedAtDue() public {
        uint256 subId = _subscribe(alice, planId);
        sm.charge(subId);
        uint64 next = _nextChargeAt(subId);
        skip(INTERVAL - 1);
        vm.expectRevert(abi.encodeWithSelector(SubscriptionManager.NotDueYet.selector, next));
        sm.charge(subId);
        skip(1);
        assertTrue(sm.charge(subId));
        assertEq(usdc.balanceOf(merchant), 2 * uint256(AMOUNT));
    }

    function test_FirstChargeIsImmediatelyDue() public {
        uint256 subId = _subscribe(alice, planId);
        assertTrue(sm.isDue(subId));
        assertTrue(sm.charge(subId));
        assertFalse(sm.isDue(subId));
    }

    function test_AnyoneCanTriggerCharge() public {
        uint256 subId = _subscribe(alice, planId);
        vm.prank(carol);
        assertTrue(sm.charge(subId));
        assertEq(usdc.balanceOf(alice), 1_000e6 - AMOUNT);
    }

    // ---------- cancel stops charges ----------

    function test_CancelStopsFutureCharges() public {
        uint256 subId = _subscribe(alice, planId);
        sm.charge(subId);
        vm.prank(alice);
        sm.cancel(subId);
        skip(INTERVAL);
        assertFalse(sm.isDue(subId));
        vm.expectRevert(SubscriptionManager.SubscriptionNotActive.selector);
        sm.charge(subId);
        assertEq(usdc.balanceOf(merchant), AMOUNT);
    }

    function test_ChargeUnknownSubscriptionReverts() public {
        vm.expectRevert(SubscriptionManager.SubscriptionNotActive.selector);
        sm.charge(999);
    }

    function test_BatchSkipsCancelledPausedAndEarly() public {
        uint256 s1 = _subscribe(alice, planId);
        uint256 s2 = _subscribe(bob, planId);
        vm.prank(alice);
        sm.cancel(s1);
        uint256[] memory ids = new uint256[](3);
        ids[0] = s1; // cancelled
        ids[1] = s2; // good
        ids[2] = 12345; // unknown
        assertEq(sm.chargeBatch(ids), 1);
        // second batch: s2 early -> skipped silently
        ids[0] = s2;
        assertEq(sm.chargeBatch(ids), 0);
        assertEq(usdc.balanceOf(merchant), AMOUNT);
    }

    // ---------- insufficient balance / allowance ----------

    function _drain(address who, uint256 leave) internal {
        uint256 amt = usdc.balanceOf(who) - leave;
        vm.prank(who);
        usdc.transfer(carol, amt);
    }

    function test_InsufficientBalanceEmitsChargeFailedAndKeepsSchedule() public {
        uint256 subId = _subscribe(alice, planId);
        _drain(alice, AMOUNT - 1);
        uint64 nextBefore = _nextChargeAt(subId);
        uint256 merchantBefore = usdc.balanceOf(merchant);

        vm.expectEmit(true, true, true, true, address(sm));
        emit SubscriptionManager.ChargeFailed(
            subId, planId, alice, SubscriptionManager.ChargeFailReason.InsufficientBalance
        );
        bool ok = sm.charge(subId);

        assertFalse(ok);
        assertEq(_nextChargeAt(subId), nextBefore);
        assertEq(sm.getSubscription(subId).lastChargedAt, 0);
        assertTrue(sm.getSubscription(subId).active);
        assertEq(usdc.balanceOf(merchant), merchantBefore);
    }

    function test_ChargeSucceedsAfterTopUpFollowingFailure() public {
        uint256 subId = _subscribe(alice, planId);
        _drain(alice, 0);
        assertFalse(sm.charge(subId));
        usdc.mint(alice, AMOUNT);
        assertTrue(sm.charge(subId));
        assertEq(usdc.balanceOf(merchant), AMOUNT);
    }

    function test_BatchWithOneFailingAndOneGoodDoesNotRevert() public {
        uint256 bad = _subscribe(alice, planId);
        uint256 good = _subscribe(bob, planId);
        _drain(alice, 0);
        uint64 badNext = _nextChargeAt(bad);

        uint256[] memory ids = new uint256[](2);
        ids[0] = bad;
        ids[1] = good;

        vm.expectEmit(true, true, true, true, address(sm));
        emit SubscriptionManager.ChargeFailed(
            bad, planId, alice, SubscriptionManager.ChargeFailReason.InsufficientBalance
        );
        vm.expectEmit(true, true, true, true, address(sm));
        emit SubscriptionManager.Charged(good, planId, bob, merchant, address(usdc), AMOUNT, uint64(block.timestamp + INTERVAL));
        uint256 n = sm.chargeBatch(ids);

        assertEq(n, 1);
        assertEq(_nextChargeAt(bad), badNext);
        assertEq(_nextChargeAt(good), uint64(block.timestamp + INTERVAL));
        assertEq(usdc.balanceOf(merchant), AMOUNT);
        assertEq(usdc.balanceOf(bob), 1_000e6 - AMOUNT);

        // reversed order also works
        skip(INTERVAL);
        usdc.mint(alice, AMOUNT);
        ids[0] = good;
        ids[1] = bad;
        assertEq(sm.chargeBatch(ids), 2);
    }

    function test_InsufficientAllowanceEmitsChargeFailed() public {
        uint256 subId = _subscribe(alice, planId);
        vm.prank(alice);
        usdc.approve(address(sm), AMOUNT - 1);
        uint64 nextBefore = _nextChargeAt(subId);

        vm.expectEmit(true, true, true, true, address(sm));
        emit SubscriptionManager.ChargeFailed(
            subId, planId, alice, SubscriptionManager.ChargeFailReason.InsufficientAllowance
        );
        assertFalse(sm.charge(subId));
        assertEq(_nextChargeAt(subId), nextBefore);
        assertEq(usdc.balanceOf(merchant), 0);
        assertEq(usdc.balanceOf(alice), 1_000e6);
    }

    function test_RevokedAllowanceFailsAfterFirstCharge() public {
        uint256 subId = _subscribe(alice, planId);
        assertTrue(sm.charge(subId));
        vm.prank(alice);
        usdc.approve(address(sm), 0);
        skip(INTERVAL);
        uint64 next = _nextChargeAt(subId);
        assertFalse(sm.charge(subId));
        assertEq(_nextChargeAt(subId), next);
    }

    function test_TokenReturningFalseYieldsTransferFailedAndRestoresSchedule() public {
        uint256 fp = _plan(address(falseTok), AMOUNT, INTERVAL);
        falseTok.mint(alice, 100e6);
        vm.prank(alice);
        falseTok.approve(address(sm), type(uint256).max);
        uint256 subId = _subscribe(alice, fp);
        SubscriptionManager.Subscription memory before_ = sm.getSubscription(subId);

        vm.expectEmit(true, true, true, true, address(sm));
        emit SubscriptionManager.ChargeFailed(subId, fp, alice, SubscriptionManager.ChargeFailReason.TransferFailed);
        assertFalse(sm.charge(subId));

        SubscriptionManager.Subscription memory after_ = sm.getSubscription(subId);
        assertEq(after_.nextChargeAt, before_.nextChargeAt);
        assertEq(after_.lastChargedAt, before_.lastChargedAt);
        assertTrue(after_.active);
        assertEq(falseTok.balanceOf(merchant), 0);
    }

    // ---------- full flow ----------

    function test_FullFlowSubscribeChargeThriceCancel() public {
        uint256 subId = _subscribe(alice, planId);
        assertEq(sm.subscriptionOf(alice, planId), subId);
        uint256 aliceStart = usdc.balanceOf(alice);

        for (uint256 i = 1; i <= 3; ++i) {
            uint64 expectedNext = uint64(block.timestamp + INTERVAL);
            vm.expectEmit(true, true, true, true, address(sm));
            emit SubscriptionManager.Charged(subId, planId, alice, merchant, address(usdc), AMOUNT, expectedNext);
            assertTrue(sm.charge(subId));

            assertEq(_nextChargeAt(subId), expectedNext);
            assertEq(sm.getSubscription(subId).lastChargedAt, uint64(block.timestamp));
            assertEq(usdc.balanceOf(merchant), i * uint256(AMOUNT));
            assertEq(usdc.balanceOf(alice), aliceStart - i * uint256(AMOUNT));
            if (i < 3) skip(INTERVAL);
        }

        vm.expectEmit(true, true, true, true, address(sm));
        emit SubscriptionManager.Cancelled(subId, planId, alice);
        vm.prank(alice);
        sm.cancel(subId);
        assertEq(sm.subscriptionOf(alice, planId), 0);

        skip(INTERVAL);
        vm.expectRevert(SubscriptionManager.SubscriptionNotActive.selector);
        sm.charge(subId);
        assertEq(usdc.balanceOf(merchant), 3 * uint256(AMOUNT));
    }

    function test_ChargeLateSchedulesFromNow() public {
        uint256 subId = _subscribe(alice, planId);
        sm.charge(subId);
        skip(INTERVAL * 5); // very late
        sm.charge(subId);
        assertEq(_nextChargeAt(subId), uint64(block.timestamp + INTERVAL));
        // no catch-up charges
        vm.expectRevert(abi.encodeWithSelector(SubscriptionManager.NotDueYet.selector, _nextChargeAt(subId)));
        sm.charge(subId);
    }

    // ---------- fuzz ----------

    function testFuzz_ChargeNeverMovesMoreThanPlanAmountNorBeforeDue(
        uint96 amount,
        uint32 interval,
        uint256 funds,
        uint256 elapsed
    ) public {
        amount = uint96(bound(amount, 1, 1e12));
        interval = uint32(bound(interval, sm.MIN_INTERVAL(), sm.MAX_INTERVAL()));
        funds = bound(funds, 0, 3e12);
        elapsed = bound(elapsed, 0, 2 * uint256(interval));

        uint256 pid = _plan(address(usdc), amount, interval);
        address payer = makeAddr("fuzzPayer");
        usdc.mint(payer, funds);
        vm.prank(payer);
        usdc.approve(address(sm), type(uint256).max);
        uint256 subId = _subscribe(payer, pid);

        uint256 merchantBefore = usdc.balanceOf(merchant);
        bool ok = sm.charge(subId);
        uint256 moved = usdc.balanceOf(merchant) - merchantBefore;
        assertLe(moved, amount);
        assertEq(ok, funds >= amount);
        assertEq(moved, ok ? amount : 0);
        if (!ok) return;

        uint64 next = _nextChargeAt(subId);
        assertEq(next, uint64(block.timestamp + interval));
        skip(elapsed);
        uint256 balBefore = usdc.balanceOf(merchant);
        if (block.timestamp < next) {
            vm.expectRevert(abi.encodeWithSelector(SubscriptionManager.NotDueYet.selector, next));
            sm.charge(subId);
            assertEq(usdc.balanceOf(merchant), balBefore);
        } else {
            bool ok2 = sm.charge(subId);
            assertLe(usdc.balanceOf(merchant) - balBefore, amount);
            assertEq(ok2, funds >= 2 * uint256(amount));
        }
    }
}
