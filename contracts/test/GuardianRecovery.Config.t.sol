// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Account as OZAccount} from "@openzeppelin/contracts/account/Account.sol";
import {GuardianRecovery} from "../GuardianRecovery.sol";
import {GuardianRecoveryTestBase} from "./GuardianRecovery.Base.t.sol";

/// @dev Guardian-configuration timelock and validation. The account starts with NO guardians.
contract GuardianRecoveryConfigTest is GuardianRecoveryTestBase {
    function _queue(address[] memory gs, uint8 t, uint32 cd, uint32 rd) internal {
        vm.prank(ENTRY_POINT);
        account.queueGuardianChange(gs, t, cd, rd);
    }

    function _expectInvalidConfig() internal {
        vm.expectRevert(GuardianRecovery.InvalidGuardianConfiguration.selector);
    }

    function _expectInvalidDelay() internal {
        vm.expectRevert(GuardianRecovery.InvalidGuardianDelay.selector);
    }

    // ---------- initial state ----------

    function test_InitialGuardianState() public view {
        (address[] memory gs, uint8 t) = account.getGuardians();
        assertEq(gs.length, 0);
        assertEq(t, 0);
        assertEq(account.guardianChangeDelay(), 2 days);
        assertEq(account.recoveryDelay(), 2 days);
        assertEq(account.getPendingGuardianChange().executableAt, 0);
        assertEq(account.recoveryCount(), 0);
        assertEq(account.MAX_GUARDIANS(), 7);
        assertEq(account.MIN_DELAY(), 1 days);
        assertEq(account.DEFAULT_DELAY(), 2 days);
        assertEq(account.MAX_DELAY(), 30 days);
        assertFalse(account.isGuardian(g1));
    }

    // ---------- (4) timelock ----------

    function test_FirstSetupIsTimelocked_ExecuteBeforeAndAtDelay() public {
        address[] memory gs = _arr(g1, g2, g3);
        uint64 at = _ts() + 48 hours;
        vm.expectEmit(false, false, false, true, address(account));
        emit GuardianRecovery.GuardiansChangeQueued(gs, 2, 3 days, 4 days, at);
        _queue(gs, 2, 3 days, 4 days);

        GuardianRecovery.PendingGuardianChange memory p = account.getPendingGuardianChange();
        assertEq(p.executableAt, at);
        assertEq(p.threshold, 2);
        assertEq(p.changeDelay, 3 days);
        assertEq(p.recoveryDelay, 4 days);
        assertEq(p.guardians, gs);
        assertFalse(account.isGuardian(g1)); // not applied yet

        vm.warp(at - 1);
        vm.expectRevert(abi.encodeWithSelector(GuardianRecovery.GuardianChangeNotReady.selector, at));
        account.executeGuardianChange();
        bytes[] memory none = _keys();
        vm.prank(g1);
        vm.expectRevert(GuardianRecovery.NotGuardian.selector);
        account.initiateRecovery(k3, none);

        vm.warp(at);
        vm.expectEmit(false, false, false, true, address(account));
        emit GuardianRecovery.GuardiansChangeExecuted(gs, 2, 3 days, 4 days);
        vm.prank(relayer); // permissionless
        account.executeGuardianChange();

        (address[] memory got, uint8 t) = account.getGuardians();
        assertEq(got, gs);
        assertEq(t, 2);
        assertTrue(account.isGuardian(g1) && account.isGuardian(g2) && account.isGuardian(g3));
        assertEq(account.guardianChangeDelay(), 3 days);
        assertEq(account.recoveryDelay(), 4 days);
        assertEq(account.getPendingGuardianChange().executableAt, 0);
    }

    function test_ExecuteAndCancelWithNothingPendingRevert() public {
        vm.expectRevert(GuardianRecovery.NoGuardianChangePending.selector);
        account.executeGuardianChange();
        _asEntryPoint();
        vm.expectRevert(GuardianRecovery.NoGuardianChangePending.selector);
        account.cancelGuardianChange();
    }

    function test_QueueAndCancelAreSignerOnly() public {
        address[] memory gs = _arr(g1);
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(OZAccount.AccountUnauthorized.selector, alice));
        account.queueGuardianChange(gs, 1, D2, D2);

        _queue(gs, 1, D2, D2);
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(OZAccount.AccountUnauthorized.selector, alice));
        account.cancelGuardianChange();
        assertTrue(account.getPendingGuardianChange().executableAt != 0);
    }

    function test_OwnerCancelGuardianChange_NothingApplied() public {
        address[] memory gs = _arr(g1);
        _queue(gs, 1, D2, D2);
        vm.expectEmit(false, false, false, false, address(account));
        emit GuardianRecovery.GuardiansChangeCancelled();
        _asEntryPoint();
        account.cancelGuardianChange();

        assertEq(account.getPendingGuardianChange().executableAt, 0);
        skip(30 days);
        vm.expectRevert(GuardianRecovery.NoGuardianChangePending.selector);
        account.executeGuardianChange();
        (address[] memory got, uint8 t) = account.getGuardians();
        assertEq(got.length, 0);
        assertEq(t, 0);
        assertFalse(account.isGuardian(g1));
        // a fresh change can be queued after cancelling
        _queue(gs, 1, D2, D2);
        assertTrue(account.getPendingGuardianChange().executableAt != 0);
    }

    function test_SecondQueueWhilePendingReverts() public {
        _queue(_arr(g1), 1, D2, D2);
        address[] memory gs = _arr(g2);
        _asEntryPoint();
        vm.expectRevert(GuardianRecovery.GuardianChangeAlreadyPending.selector);
        account.queueGuardianChange(gs, 1, D2, D2);
        // still pending even after maturing, until executed
        skip(10 days);
        _asEntryPoint();
        vm.expectRevert(GuardianRecovery.GuardianChangeAlreadyPending.selector);
        account.queueGuardianChange(gs, 1, D2, D2);
    }

    // ---------- validation ----------

    function test_Validation_MoreThanSevenReverts() public {
        address[] memory eight = new address[](8);
        for (uint256 i; i < 8; ++i) eight[i] = address(uint160(0x1000 + i));
        _asEntryPoint();
        _expectInvalidConfig();
        account.queueGuardianChange(eight, 1, D2, D2);
        // exactly seven is fine
        address[] memory seven = new address[](7);
        for (uint256 i; i < 7; ++i) seven[i] = address(uint160(0x1000 + i));
        _queue(seven, 7, D2, D2);
        assertEq(account.getPendingGuardianChange().guardians.length, 7);
    }

    function test_Validation_DuplicateZeroAndSelfReverts() public {
        address[] memory dup = _arr(g1, g2, g1);
        _asEntryPoint();
        _expectInvalidConfig();
        account.queueGuardianChange(dup, 1, D2, D2);

        address[] memory zero = _arr(g1, address(0));
        _asEntryPoint();
        _expectInvalidConfig();
        account.queueGuardianChange(zero, 1, D2, D2);

        address[] memory self = _arr(g1, address(account));
        _asEntryPoint();
        _expectInvalidConfig();
        account.queueGuardianChange(self, 1, D2, D2);
    }

    function test_Validation_ThresholdReverts() public {
        address[] memory two = _arr(g1, g2);
        _asEntryPoint();
        _expectInvalidConfig();
        account.queueGuardianChange(two, 0, D2, D2); // zero with non-empty list
        _asEntryPoint();
        _expectInvalidConfig();
        account.queueGuardianChange(two, 3, D2, D2); // above length
        address[] memory empty = new address[](0);
        _asEntryPoint();
        _expectInvalidConfig();
        account.queueGuardianChange(empty, 1, D2, D2); // nonzero with empty list
    }

    function test_Validation_DelayBoundsRevert() public {
        address[] memory gs = _arr(g1);
        uint32[4] memory bad = [uint32(1 days - 1), uint32(30 days + 1), uint32(0), type(uint32).max];
        for (uint256 i; i < bad.length; ++i) {
            _asEntryPoint();
            _expectInvalidDelay();
            account.queueGuardianChange(gs, 1, bad[i], D2);
            _asEntryPoint();
            _expectInvalidDelay();
            account.queueGuardianChange(gs, 1, D2, bad[i]);
        }
        assertEq(account.getPendingGuardianChange().executableAt, 0);
    }

    function test_Validation_DelayBoundariesAccepted() public {
        _queue(_arr(g1), 1, 1 days, 30 days);
        assertEq(account.getPendingGuardianChange().changeDelay, 1 days);
        assertEq(account.getPendingGuardianChange().recoveryDelay, 30 days);
        _asEntryPoint();
        account.cancelGuardianChange();
        _queue(_arr(g1), 1, 30 days, 1 days);
        assertEq(account.getPendingGuardianChange().changeDelay, 30 days);
    }

    // ---------- delays take effect only after execution ----------

    function test_DelaysTakeEffectOnlyAfterChangeExecutes() public {
        _setGuardians(_arr(g1), 1); // cd = rd = 2 days
        uint64 queuedAt = _ts();
        _queue(_arr(g1), 1, 5 days, 10 days);
        assertEq(account.getPendingGuardianChange().executableAt, queuedAt + 2 days); // old change delay
        assertEq(account.guardianChangeDelay(), 2 days);
        assertEq(account.recoveryDelay(), 2 days);

        // a recovery started while the change is pending still uses the OLD recovery delay
        _initiate(g1, k3, _keys());
        assertEq(account.getRecovery(1).executableAt, _ts() + 2 days);

        skip(2 days);
        account.executeGuardianChange();
        assertEq(account.guardianChangeDelay(), 5 days);
        assertEq(account.recoveryDelay(), 10 days);
        assertFalse(account.getRecovery(1).active); // active recovery cancelled by the executed change

        _initiate(g1, k3, _keys());
        assertEq(account.getRecovery(2).executableAt, _ts() + 10 days);
        _queue(_arr(g1), 1, D2, D2);
        assertEq(account.getPendingGuardianChange().executableAt, _ts() + 5 days);
    }

    // ---------- replace / disable ----------

    function test_ChangeReplacesOldGuardians() public {
        _setGuardians(_arr(g1, g2), 2);
        _setGuardians(_arr(g3), 1);
        assertFalse(account.isGuardian(g1));
        assertFalse(account.isGuardian(g2));
        assertTrue(account.isGuardian(g3));
        (address[] memory got, uint8 t) = account.getGuardians();
        assertEq(got, _arr(g3));
        assertEq(t, 1);
    }

    function test_EmptyListDisablesRecovery() public {
        _setGuardians(_arr(g1, g2), 2);
        address[] memory empty = new address[](0);
        _setGuardians(empty, 0, 7 days, 9 days);

        (address[] memory got, uint8 t) = account.getGuardians();
        assertEq(got.length, 0);
        assertEq(t, 0);
        assertFalse(account.isGuardian(g1));
        assertEq(account.guardianChangeDelay(), 7 days);
        assertEq(account.recoveryDelay(), 9 days);
        bytes[] memory none = _keys();
        vm.prank(g1);
        vm.expectRevert(GuardianRecovery.NotGuardian.selector);
        account.initiateRecovery(k3, none);
        // owner can set guardians up again, timelocked by the new 7 day delay
        _queue(_arr(g1), 1, D2, D2);
        assertEq(account.getPendingGuardianChange().executableAt, _ts() + 7 days);
    }
}
