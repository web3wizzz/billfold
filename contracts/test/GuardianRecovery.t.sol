// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Vm} from "forge-std/Vm.sol";
import {Account as OZAccount} from "@openzeppelin/contracts/account/Account.sol";
import {BillfoldAccount} from "../BillfoldAccount.sol";
import {GuardianRecovery} from "../GuardianRecovery.sol";
import {GuardianRecoveryTestBase} from "./GuardianRecovery.Base.t.sol";

/// @dev Core recovery lifecycle: 2-of-3 guardians (g1,g2,g3), 2 day change and recovery delays.
contract GuardianRecoveryTest is GuardianRecoveryTestBase {
    function setUp() public override {
        super.setUp();
        _setGuardians(_arr(g1, g2, g3), 2);
    }

    function _reach() internal returns (uint64 executableAt) {
        _initiate(g1, k3, _keys());
        _support(g2, 1);
        executableAt = _ts() + D2;
    }

    // ---------- (1) threshold not reached ----------

    function test_ThresholdNotReached_ExecuteReverts() public {
        _initiate(g1, k3, _keys());
        vm.warp(block.timestamp + 365 days);
        vm.expectRevert(GuardianRecovery.RecoveryThresholdNotReached.selector);
        account.executeRecovery(1);
        assertFalse(account.isSigner(k3));
    }

    // ---------- (2) delay boundary ----------

    function test_ExecuteBeforeDelay_FailsOneSecondBeforeAndSucceedsAtExecutableAt() public {
        uint64 at = _reach();
        assertEq(account.getRecovery(1).executableAt, at);
        vm.warp(at - 1);
        vm.expectRevert(abi.encodeWithSelector(GuardianRecovery.RecoveryNotReady.selector, at));
        account.executeRecovery(1);
        vm.warp(at);
        vm.prank(relayer);
        account.executeRecovery(1);
        assertTrue(account.isSigner(k3));
    }

    // ---------- (3) cancel ----------

    function test_CancelByEntryPoint_ThenExecuteReverts() public {
        _reach();
        vm.expectEmit(true, true, false, true, address(account));
        emit GuardianRecovery.RecoveryCancelled(1, ENTRY_POINT);
        _asEntryPoint();
        account.cancelRecovery(1);
        assertFalse(account.getRecovery(1).active);
        skip(10 days);
        vm.expectRevert(GuardianRecovery.NoActiveRecovery.selector);
        account.executeRecovery(1);
        assertFalse(account.isSigner(k3));
    }

    function test_CancelViaAccountSelfCall() public {
        _reach();
        _asEntryPoint();
        account.execute(address(account), 0, abi.encodeCall(account.cancelRecovery, (uint256(1))));
        assertFalse(account.getRecovery(1).active);
        skip(D2);
        vm.expectRevert(GuardianRecovery.NoActiveRecovery.selector);
        account.executeRecovery(1);
    }

    function test_CancelDuringDelayBySecondPasskeyAccountSelf() public {
        _addSignerEP(k2);
        _reach();
        vm.warp(block.timestamp + D2 - 1);
        vm.expectEmit(true, true, false, true, address(account));
        emit GuardianRecovery.RecoveryCancelled(1, address(account));
        vm.prank(address(account));
        account.cancelRecovery(1);
        vm.expectRevert(GuardianRecovery.NoActiveRecovery.selector);
        account.executeRecovery(1);
    }

    function test_NonSignersCannotCancel() public {
        _reach();
        address[5] memory callers = [alice, g1, g2, relayer, address(this)];
        for (uint256 i; i < callers.length; ++i) {
            vm.prank(callers[i]);
            vm.expectRevert(abi.encodeWithSelector(OZAccount.AccountUnauthorized.selector, callers[i]));
            account.cancelRecovery(1);
        }
        assertTrue(account.getRecovery(1).active);
    }

    function test_CancelWithoutActiveRecoveryReverts() public {
        _asEntryPoint();
        vm.expectRevert(GuardianRecovery.NoActiveRecovery.selector);
        account.cancelRecovery(1);
    }

    function test_ExecuteWithoutRecoveryReverts() public {
        vm.expectRevert(GuardianRecovery.NoActiveRecovery.selector);
        account.executeRecovery(1);
    }

    // ---------- (7) double execute ----------

    function test_DoubleExecuteReverts() public {
        uint64 at = _reach();
        vm.warp(at);
        account.executeRecovery(1);
        vm.expectRevert(GuardianRecovery.NoActiveRecovery.selector);
        account.executeRecovery(1);
        assertFalse(account.getRecovery(1).active);
        assertEq(account.hasSupported(1, g1), true); // approval history is retained
    }

    // ---------- events ----------

    function test_Events_InitiateSupportExecute() public {
        bytes[] memory rm = _keys(k1);
        vm.expectEmit(true, true, false, true, address(account));
        emit GuardianRecovery.RecoveryInitiated(1, g1, k3, rm, 0);
        vm.prank(g1);
        uint256 id = account.initiateRecovery(k3, rm);
        assertEq(id, 1);
        assertEq(account.recoveryCount(), 1);

        uint64 at = _ts() + D2;
        vm.expectEmit(true, true, false, true, address(account));
        emit GuardianRecovery.RecoverySupported(1, g2, 2, at);
        _support(g2, 1);

        vm.warp(at);
        vm.expectEmit(true, false, false, true, address(account));
        emit GuardianRecovery.RecoveryExecuted(1, k3, rm);
        account.executeRecovery(1);
    }

    function test_Events_InitiateWithThresholdOneReportsExecutableAt() public {
        _setGuardians(_arr(g1), 1, 3 days, 5 days);
        bytes[] memory rm = _keys();
        uint64 at = _ts() + 5 days;
        vm.expectEmit(true, true, false, true, address(account));
        emit GuardianRecovery.RecoveryInitiated(1, g1, k3, rm, at);
        _initiate(g1, k3, rm);
        assertEq(account.getRecovery(1).executableAt, at);
    }

    // ---------- support / initiate errors ----------

    function test_SupportUnknownIdReverts() public {
        _initiate(g1, k3, _keys());
        vm.prank(g2);
        vm.expectRevert(GuardianRecovery.NoActiveRecovery.selector);
        account.supportRecovery(2);
        vm.prank(g2);
        vm.expectRevert(GuardianRecovery.NoActiveRecovery.selector);
        account.supportRecovery(0);
        assertEq(account.getRecovery(1).approvals, 1);
    }

    function test_DuplicateSupportReverts() public {
        _initiate(g1, k3, _keys());
        vm.prank(g1);
        vm.expectRevert(GuardianRecovery.AlreadySupported.selector);
        account.supportRecovery(1);
    }

    function test_SupportAfterThresholdReverts() public {
        _reach();
        vm.prank(g3);
        vm.expectRevert(GuardianRecovery.ThresholdAlreadyReached.selector);
        account.supportRecovery(1);
        // an already-supporting guardian hits AlreadySupported first
        vm.prank(g1);
        vm.expectRevert(GuardianRecovery.AlreadySupported.selector);
        account.supportRecovery(1);
    }

    function test_SupportWithoutActiveRecoveryReverts() public {
        vm.prank(g1);
        vm.expectRevert(GuardianRecovery.NoActiveRecovery.selector);
        account.supportRecovery(1);
    }

    function test_NonGuardianInitiateAndSupportRevert() public {
        bytes[] memory none = _keys();
        vm.prank(alice);
        vm.expectRevert(GuardianRecovery.NotGuardian.selector);
        account.initiateRecovery(k3, none);
        vm.prank(ENTRY_POINT);
        vm.expectRevert(GuardianRecovery.NotGuardian.selector);
        account.initiateRecovery(k3, none);

        _initiate(g1, k3, none);
        vm.prank(alice);
        vm.expectRevert(GuardianRecovery.NotGuardian.selector);
        account.supportRecovery(1);
    }

    function test_ContractGuardianDirectCall() public {
        _setGuardians(_arr(address(cg), g2), 1);
        bytes memory data = abi.encodeCall(account.initiateRecovery, (k3, _keys()));
        cg.forward(address(account), data);
        assertEq(account.getRecovery(1).id, 1);
        assertTrue(account.hasSupported(1, address(cg)));
    }

    // ---------- independent proposals (no replacement) ----------

    function test_NewInitiationIsIndependent_FirstProposalKeepsItsApprovals() public {
        _initiate(g1, k3, _keys());
        bytes memory other = abi.encodePacked(makeAddr("otherSigner"));
        bytes[] memory none = _keys();
        vm.recordLogs();
        vm.expectEmit(true, true, false, true, address(account));
        emit GuardianRecovery.RecoveryInitiated(2, g2, other, none, 0);
        uint256 id = _initiate(g2, other, none);
        assertEq(id, 2);
        assertEq(account.recoveryCount(), 2);

        // no RecoveryCancelled was emitted: the first proposal was not replaced
        Vm.Log[] memory logs = vm.getRecordedLogs();
        for (uint256 i; i < logs.length; ++i) {
            assertTrue(logs[i].topics[0] != GuardianRecovery.RecoveryCancelled.selector);
        }

        GuardianRecovery.Recovery memory r1 = account.getRecovery(1);
        assertTrue(r1.active);
        assertEq(r1.approvals, 1);
        assertEq(r1.newSigner, k3);
        GuardianRecovery.Recovery memory r = account.getRecovery(2);
        assertEq(r.id, 2);
        assertEq(r.approvals, 1);
        assertEq(r.newSigner, other);
        assertTrue(account.hasSupported(2, g2));
        assertFalse(account.hasSupported(2, g1)); // g1's approval of #1 does not count for #2
        assertTrue(account.hasSupported(1, g1));
        assertFalse(account.hasSupported(1, g2));

        _support(g3, 1); // proposal #1 can still be supported and reaches the threshold
        assertEq(account.getRecovery(1).approvals, 2);
        assertTrue(account.getRecovery(1).executableAt != 0);
        _support(g1, 2); // g1 must approve #2 separately
        assertEq(account.getRecovery(2).approvals, 2);
    }

    function test_InitiateWhileAnotherIsThresholdReachedSucceeds() public {
        uint64 at = _reach();
        bytes[] memory none = _keys();
        bytes memory other = abi.encodePacked(makeAddr("x"));
        assertEq(_initiate(g3, other, none), 2);
        GuardianRecovery.Recovery memory r1 = account.getRecovery(1);
        assertTrue(r1.active);
        assertEq(r1.executableAt, at); // the approved proposal is untouched
        assertEq(r1.approvals, 2);
        assertEq(account.getRecovery(2).approvals, 1);
    }

    // ---------- initiateRecovery validation ----------

    function test_Initiate_NewSignerAlreadySignerReverts() public {
        bytes[] memory none = _keys();
        vm.prank(g1);
        vm.expectRevert(GuardianRecovery.InvalidRecoveryRequest.selector);
        account.initiateRecovery(k1, none);
    }

    function test_Initiate_NewSignerTooShortReverts() public {
        bytes[] memory none = _keys();
        bytes memory short = new bytes(19);
        vm.prank(g1);
        vm.expectRevert(GuardianRecovery.InvalidRecoveryRequest.selector);
        account.initiateRecovery(short, none);
        vm.prank(g1);
        vm.expectRevert(GuardianRecovery.InvalidRecoveryRequest.selector);
        account.initiateRecovery("", none);
        // exactly 20 bytes (raw address signer) is accepted
        bytes memory twenty = abi.encodePacked(makeAddr("twenty"));
        assertEq(_initiate(g1, twenty, none), 1);
    }

    function test_Initiate_RemovingNonSignerReverts() public {
        bytes[] memory rm = _keys(k2); // k2 is not a signer yet
        vm.prank(g1);
        vm.expectRevert(GuardianRecovery.InvalidRecoveryRequest.selector);
        account.initiateRecovery(k3, rm);
    }

    function test_Initiate_DuplicateRemovalsRevert() public {
        _addSignerEP(k2);
        bytes[] memory rm = _keys(k2, k2);
        vm.prank(g1);
        vm.expectRevert(GuardianRecovery.InvalidRecoveryRequest.selector);
        account.initiateRecovery(k3, rm);
    }

    function test_Initiate_RemovalBelowThresholdReverts() public {
        _addSignerEP(k2);
        _asEntryPoint();
        account.setThreshold(2);
        bytes[] memory rm = _keys(k1, k2); // 2 + 1 - 2 = 1 < threshold 2
        vm.prank(g1);
        vm.expectRevert(GuardianRecovery.RecoveryWouldBreakThreshold.selector);
        account.initiateRecovery(k3, rm);
        // removing just one keeps count (2) >= threshold (2)
        assertEq(_initiate(g1, k3, _keys(k1)), 1);
    }

    // ---------- stale / racing signer changes ----------

    function test_StaleRemovalIsSkipped() public {
        _addSignerEP(k2);
        bytes[] memory rm = _keys(k1);
        _initiate(g1, k3, rm);
        _support(g2, 1);
        _removeSignerEP(k1); // removed before execution
        skip(D2);
        vm.expectEmit(true, false, false, true, address(account));
        emit GuardianRecovery.RecoveryExecuted(1, k3, rm); // original list reported
        account.executeRecovery(1);
        assertFalse(account.isSigner(k1));
        assertTrue(account.isSigner(k2));
        assertTrue(account.isSigner(k3));
        assertEq(account.getSignerCount(), 2);
    }

    function test_NewSignerAddedMeanwhileDoesNotRevert() public {
        _initiate(g1, k3, _keys(k1));
        _support(g2, 1);
        _addSignerEP(k3);
        skip(D2);
        account.executeRecovery(1);
        assertTrue(account.isSigner(k3));
        assertFalse(account.isSigner(k1));
        assertEq(account.getSignerCount(), 1);
    }

    // ---------- recovery changes only the signer set ----------

    function test_RecoveryOnlyChangesSignerSet() public {
        usdc.mint(address(account), 500e6);
        vm.deal(address(account), 3 ether);
        (address[] memory gsBefore, uint8 thrBefore) = account.getGuardians();
        uint64 thresholdBefore = account.threshold();
        uint32 cdBefore = account.guardianChangeDelay();
        uint32 rdBefore = account.recoveryDelay();

        _initiate(g1, k3, _keys(k1));
        _support(g2, 1);
        skip(D2);
        account.executeRecovery(1);

        assertEq(usdc.balanceOf(address(account)), 500e6);
        assertEq(address(account).balance, 3 ether);
        assertEq(account.threshold(), thresholdBefore);
        (address[] memory gsAfter, uint8 thrAfter) = account.getGuardians();
        assertEq(gsAfter, gsBefore);
        assertEq(thrAfter, thrBefore);
        assertEq(account.guardianChangeDelay(), cdBefore);
        assertEq(account.recoveryDelay(), rdBefore);
        assertTrue(account.isGuardian(g1) && account.isGuardian(g2) && account.isGuardian(g3));
        assertEq(account.getPendingGuardianChange().executableAt, 0);
    }

    function test_GuardiansCannotCallAnyOwnerFunction() public {
        bytes[] memory ks = _keys(k2);
        BillfoldAccount.Call[] memory calls = new BillfoldAccount.Call[](0);
        address[] memory gs = _arr(g1);
        bytes memory err = abi.encodeWithSelector(OZAccount.AccountUnauthorized.selector, g1);
        vm.startPrank(g1);
        vm.expectRevert(err);
        account.execute(bob, 0, "");
        vm.expectRevert(err);
        account.executeBatch(calls);
        vm.expectRevert(err);
        account.addSigners(ks);
        vm.expectRevert(err);
        account.removeSigners(ks);
        vm.expectRevert(err);
        account.setThreshold(1);
        vm.expectRevert(err);
        account.queueGuardianChange(gs, 1, D2, D2);
        vm.expectRevert(err);
        account.cancelGuardianChange();
        vm.expectRevert(err);
        account.cancelRecovery(1);
        vm.stopPrank();
    }
}
