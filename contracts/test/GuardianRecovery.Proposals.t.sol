// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Vm} from "forge-std/Vm.sol";
import {Account as OZAccount} from "@openzeppelin/contracts/account/Account.sol";
import {GuardianRecovery} from "../GuardianRecovery.sol";
import {GuardianRecoveryTestBase} from "./GuardianRecovery.Base.t.sol";

/// @dev Independent-proposal semantics. Guardians g1 (H1), g2 (H2) honest, g3 (M) malicious; 2-of-3, 2 day delays.
contract GuardianRecoveryProposalsTest is GuardianRecoveryTestBase {
    address internal honest1;
    address internal honest2;
    address internal mallory;

    function setUp() public override {
        super.setUp();
        _setGuardians(_arr(g1, g2, g3), 2);
        (honest1, honest2, mallory) = (g1, g2, g3);
    }

    function _junk(uint256 i) internal pure returns (bytes memory) {
        return abi.encodePacked(address(uint160(0xBAD000 + i)));
    }

    function _countCancelledLogs() internal returns (uint256 n) {
        Vm.Log[] memory logs = vm.getRecordedLogs();
        for (uint256 i; i < logs.length; ++i) {
            if (logs[i].topics[0] == GuardianRecovery.RecoveryCancelled.selector) ++n;
        }
    }

    // ================= (1) griefing resistance =================

    function test_Griefing_MaliciousProposalsNeverEraseHonestApprovals() public {
        bytes[] memory none = _keys();
        bytes[] memory rm = _keys(k1);

        uint256 junk1 = _initiate(mallory, _junk(1), none); // M spams before the honest proposal
        uint256 p = _initiate(honest1, k3, rm);
        assertEq(account.getRecovery(p).approvals, 1);

        for (uint256 i = 2; i < 8; ++i) {
            _initiate(mallory, _junk(i), none);
            GuardianRecovery.Recovery memory r = account.getRecovery(p);
            assertTrue(r.active);
            assertEq(r.approvals, 1);
            assertTrue(account.hasSupported(p, honest1));
        }

        _support(honest2, p);
        uint64 at = _ts() + D2;
        assertEq(account.getRecovery(p).approvals, 2);
        assertEq(account.getRecovery(p).executableAt, at);

        // further spam after the threshold is reached changes nothing for P
        for (uint256 i = 10; i < 14; ++i) {
            _initiate(mallory, _junk(i), none);
        }
        assertEq(account.getRecovery(p).approvals, 2);
        assertEq(account.getRecovery(p).executableAt, at);
        assertTrue(account.hasSupported(p, honest1) && account.hasSupported(p, honest2));

        // M's own proposals cannot reach the threshold alone, so they can never execute
        vm.expectRevert(GuardianRecovery.RecoveryThresholdNotReached.selector);
        account.executeRecovery(junk1);
        assertFalse(account.getRecovery(junk1).executableAt != 0);

        vm.warp(at - 1);
        vm.expectRevert(abi.encodeWithSelector(GuardianRecovery.RecoveryNotReady.selector, at));
        account.executeRecovery(p);
        vm.warp(at);
        vm.prank(relayer);
        account.executeRecovery(p);

        assertTrue(account.isSigner(k3));
        assertFalse(account.isSigner(k1));
        assertEq(account.getSignerCount(), 1);
        assertFalse(account.isSigner(_junk(1)));
    }

    function test_Griefing_MaliciousCannotSupportTwiceOrSupportOwnProposalToThreshold() public {
        bytes[] memory none = _keys();
        uint256 junk = _initiate(mallory, _junk(1), none);
        vm.prank(mallory);
        vm.expectRevert(GuardianRecovery.AlreadySupported.selector);
        account.supportRecovery(junk);
        assertEq(account.getRecovery(junk).approvals, 1);
    }

    // ================= (2) executing P voids older proposals =================

    function test_ExecuteVoidsOlderProposals_ButLaterProposalStaysValid() public {
        bytes[] memory none = _keys();
        uint256 old1 = _initiate(mallory, _junk(1), none);
        uint256 p = _initiate(honest1, k3, none);
        uint256 old2 = _initiate(mallory, _junk(2), none);
        uint256 old3 = _initiate(honest1, _junk(3), none); // also reaches the threshold before P executes
        _support(honest2, p);
        _support(honest2, old3);
        uint64 at = _ts() + D2;

        vm.warp(at);
        vm.expectEmit(true, false, false, true, address(account));
        emit GuardianRecovery.RecoveryExecuted(p, k3, none);
        account.executeRecovery(p);

        uint256[3] memory olds = [old1, old2, old3];
        for (uint256 i; i < 3; ++i) {
            assertFalse(account.getRecovery(olds[i]).active);
            vm.prank(honest2);
            vm.expectRevert(GuardianRecovery.NoActiveRecovery.selector);
            account.supportRecovery(olds[i]);
            vm.expectRevert(GuardianRecovery.NoActiveRecovery.selector);
            account.executeRecovery(olds[i]);
        }
        assertFalse(account.isSigner(_junk(3))); // the threshold-reached older proposal never applied
        assertTrue(account.hasSupported(old1, mallory)); // history retained

        // supporting a voided proposal via signature also reverts
        uint256 dl = block.timestamp + 1 hours;
        bytes memory sig = _sign(gpk3, account.supportRecoveryDigest(g3, old1, dl));
        vm.expectRevert(GuardianRecovery.NoActiveRecovery.selector);
        account.supportRecoveryBySig(g3, old1, dl, sig);

        // a proposal initiated afterwards remains valid and can complete
        uint256 later = _initiate(mallory, k2, none);
        assertEq(later, 5);
        assertTrue(account.getRecovery(later).active);
        _support(honest1, later);
        skip(D2);
        account.executeRecovery(later);
        assertTrue(account.isSigner(k2));
    }

    function test_ExecuteNewerProposalFirstVoidsOlderApprovedOne() public {
        bytes[] memory none = _keys();
        uint256 a = _initiate(honest1, k3, none);
        _support(honest2, a);
        uint256 b = _initiate(honest1, k2, none);
        _support(honest2, b);
        skip(D2);
        account.executeRecovery(b);
        assertTrue(account.isSigner(k2));
        vm.expectRevert(GuardianRecovery.NoActiveRecovery.selector);
        account.executeRecovery(a);
        assertFalse(account.isSigner(k3));
    }

    // ================= (3) executeGuardianChange voids all proposals =================

    function test_ExecuteGuardianChangeVoidsAllAndEmitsAggregateEvent() public {
        bytes[] memory none = _keys();
        address[] memory next = _arr(g1, g2);
        vm.prank(ENTRY_POINT);
        account.queueGuardianChange(next, 2, D2, D2);

        uint256 a = _initiate(g1, _junk(1), none);
        uint256 b = _initiate(g2, k3, none);
        _support(g3, b); // threshold reached
        assertEq(account.recoveryCount(), 2);
        skip(D2);

        vm.expectEmit(true, true, false, true, address(account));
        emit GuardianRecovery.RecoveryCancelled(2, address(account));
        vm.expectEmit(false, false, false, true, address(account));
        emit GuardianRecovery.GuardiansChangeExecuted(next, 2, D2, D2);
        vm.recordLogs();
        account.executeGuardianChange();
        assertEq(_countCancelledLogs(), 1); // one aggregate event, not one per proposal

        assertFalse(account.getRecovery(a).active);
        assertFalse(account.getRecovery(b).active);
        vm.prank(g2);
        vm.expectRevert(GuardianRecovery.NoActiveRecovery.selector);
        account.supportRecovery(a);
        vm.expectRevert(GuardianRecovery.NoActiveRecovery.selector);
        account.executeRecovery(b);
        assertFalse(account.isSigner(k3));

        // a proposal created after the change remains valid
        uint256 c = _initiate(g1, k3, none);
        assertEq(c, 3);
        _support(g2, c);
        skip(D2);
        account.executeRecovery(c);
        assertTrue(account.isSigner(k3));
    }

    function test_ExecuteGuardianChange_NoAggregateEventWhenNothingActive() public {
        bytes[] memory none = _keys();
        // case 1: no proposals at all
        vm.prank(ENTRY_POINT);
        account.queueGuardianChange(_arr(g1, g2), 2, D2, D2);
        skip(D2);
        vm.recordLogs();
        account.executeGuardianChange();
        assertEq(_countCancelledLogs(), 0);

        // case 2: the only proposal was cancelled individually
        uint256 a = _initiate(g1, k3, none);
        vm.prank(ENTRY_POINT);
        account.cancelRecovery(a);
        vm.prank(ENTRY_POINT);
        account.queueGuardianChange(_arr(g1, g3), 2, D2, D2);
        skip(D2);
        vm.recordLogs();
        account.executeGuardianChange();
        assertEq(_countCancelledLogs(), 0);

        // case 3: proposals already voided by an executed recovery
        uint256 x = _initiate(g1, k3, none);
        _support(g3, x); // threshold reached (guardians are now g1, g3)
        uint256 b = _initiate(g3, k2, none);
        skip(D2);
        account.executeRecovery(x);
        assertFalse(account.getRecovery(b).active);
        vm.prank(ENTRY_POINT);
        account.queueGuardianChange(_arr(g1, g2), 2, D2, D2);
        skip(D2);
        vm.recordLogs();
        account.executeGuardianChange();
        assertEq(_countCancelledLogs(), 0);
    }

    function test_ExecuteGuardianChange_AggregateEventWhenOneOfTwoWasCancelled() public {
        bytes[] memory none = _keys();
        uint256 a = _initiate(g1, k3, none);
        uint256 b = _initiate(g2, k2, none);
        vm.prank(ENTRY_POINT);
        account.cancelRecovery(a);
        vm.prank(ENTRY_POINT);
        account.queueGuardianChange(_arr(g1, g2), 2, D2, D2);
        skip(D2);
        vm.expectEmit(true, true, false, true, address(account));
        emit GuardianRecovery.RecoveryCancelled(2, address(account));
        account.executeGuardianChange();
        assertFalse(account.getRecovery(b).active);
    }

    // ================= (4) cancelRecovery(id) cancels only that proposal =================

    function test_CancelRecoveryCancelsOnlyThatProposal() public {
        bytes[] memory none = _keys();
        uint256 a = _initiate(g1, k3, none);
        uint256 b = _initiate(g2, k2, none);
        uint256 c = _initiate(g1, _junk(1), none);

        vm.expectEmit(true, true, false, true, address(account));
        emit GuardianRecovery.RecoveryCancelled(b, ENTRY_POINT);
        _asEntryPoint();
        account.cancelRecovery(b);

        assertTrue(account.getRecovery(a).active);
        assertFalse(account.getRecovery(b).active);
        assertTrue(account.getRecovery(c).active);
        assertEq(account.getRecovery(a).approvals, 1);

        vm.prank(g3);
        vm.expectRevert(GuardianRecovery.NoActiveRecovery.selector);
        account.supportRecovery(b);
        assertTrue(account.hasSupported(b, g2)); // history retained

        _support(g2, a);
        skip(D2);
        vm.expectRevert(GuardianRecovery.NoActiveRecovery.selector);
        account.executeRecovery(b);
        account.executeRecovery(a);
        assertTrue(account.isSigner(k3));
        assertFalse(account.isSigner(k2));
    }

    function test_CancelViaAccountSelfCallTargetsOneId() public {
        bytes[] memory none = _keys();
        uint256 a = _initiate(g1, k3, none);
        uint256 b = _initiate(g2, k2, none);
        vm.expectEmit(true, true, false, true, address(account));
        emit GuardianRecovery.RecoveryCancelled(a, address(account));
        vm.prank(address(account));
        account.cancelRecovery(a);
        assertFalse(account.getRecovery(a).active);
        assertTrue(account.getRecovery(b).active);
    }

    function test_CancelVoidUnknownOrExecutedIdReverts() public {
        bytes[] memory none = _keys();
        uint256 a = _initiate(g1, k3, none);
        _support(g2, a);
        uint256 older = _initiate(g3, _junk(1), none);
        skip(D2);
        account.executeRecovery(a); // `a` executed; `older` (created before execution) voided

        _asEntryPoint();
        vm.expectRevert(GuardianRecovery.NoActiveRecovery.selector);
        account.cancelRecovery(a); // executed
        _asEntryPoint();
        vm.expectRevert(GuardianRecovery.NoActiveRecovery.selector);
        account.cancelRecovery(older); // void
        _asEntryPoint();
        vm.expectRevert(GuardianRecovery.NoActiveRecovery.selector);
        account.cancelRecovery(0); // unknown
        _asEntryPoint();
        vm.expectRevert(GuardianRecovery.NoActiveRecovery.selector);
        account.cancelRecovery(999); // unknown

        // already-cancelled id
        uint256 c = _initiate(g1, k2, none);
        _asEntryPoint();
        account.cancelRecovery(c);
        _asEntryPoint();
        vm.expectRevert(GuardianRecovery.NoActiveRecovery.selector);
        account.cancelRecovery(c);
    }

    function test_NonSignerCannotCancelAnyId() public {
        uint256 a = _initiate(g1, k3, _keys());
        vm.prank(g1);
        vm.expectRevert(abi.encodeWithSelector(OZAccount.AccountUnauthorized.selector, g1));
        account.cancelRecovery(a);
        assertTrue(account.getRecovery(a).active);
    }

    // ================= relayed initiation / support target one proposal =================

    function test_InitiateBySigCreatesIndependentProposal() public {
        bytes[] memory none = _keys();
        uint256 a = _initiate(g1, k3, none);
        uint256 dl = block.timestamp + 1 hours;
        bytes memory sig = _sign(gpk2, account.initiateRecoveryDigest(g2, k2, none, account.initiationNonce(g2), dl));
        vm.prank(relayer);
        uint256 b = account.initiateRecoveryBySig(g2, k2, none, dl, sig);
        assertEq(b, 2);
        assertTrue(account.getRecovery(a).active);
        assertEq(account.getRecovery(a).approvals, 1);
        assertEq(account.getRecovery(b).newSigner, k2);
    }

    function test_SupportBySigTargetsSpecificProposal() public {
        bytes[] memory none = _keys();
        uint256 a = _initiate(g1, k3, none);
        uint256 b = _initiate(g1, k2, none);
        uint256 dl = block.timestamp + 1 hours;
        bytes memory sig = _sign(gpk3, account.supportRecoveryDigest(g3, b, dl));
        vm.prank(relayer);
        account.supportRecoveryBySig(g3, b, dl, sig);
        assertEq(account.getRecovery(b).approvals, 2);
        assertTrue(account.getRecovery(b).executableAt != 0);
        assertEq(account.getRecovery(a).approvals, 1);
        assertEq(account.getRecovery(a).executableAt, 0);
        // a signature for b cannot approve a
        vm.expectRevert(GuardianRecovery.InvalidRecoverySignature.selector);
        account.supportRecoveryBySig(g3, a, dl, sig);
        // the same guardian can approve different proposals separately
        _support(g3, a);
        assertEq(account.getRecovery(a).approvals, 2);
    }
}
