// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Account as OZAccount} from "@openzeppelin/contracts/account/Account.sol";
import {BillfoldAccount} from "../BillfoldAccount.sol";
import {GuardianRecovery} from "../GuardianRecovery.sol";
import {GuardianRecoveryTestBase} from "./GuardianRecovery.Base.t.sol";

contract GuardianRecoveryScenariosTest is GuardianRecoveryTestBase {
    // ================= (5) stolen single passkey =================

    /// @dev Account has passkeys A (k1, stolen) and B (k2) plus 2-of-3 guardians already configured.
    function _stolenSetup() internal {
        _addSignerEP(k2);
        _setGuardians(_arr(g1, g2, g3), 2);
    }

    function _attackerQueue() internal returns (uint64 at) {
        bytes memory data = abi.encodeCall(account.queueGuardianChange, (_arr(attacker), 1, 1 days, 1 days));
        at = _ts() + D2;
        _asEntryPoint(); // attacker's userOp signed with stolen passkey A executes as the account
        account.execute(address(account), 0, data);
    }

    function test_StolenPasskey_QueuedChangeCannotExecuteEarlyAndLegitimateKeyCancels() public {
        _stolenSetup();
        uint64 at = _attackerQueue();
        assertEq(account.getPendingGuardianChange().executableAt, at);
        assertFalse(account.isGuardian(attacker)); // nothing is instant

        vm.warp(at - 1);
        vm.expectRevert(abi.encodeWithSelector(GuardianRecovery.GuardianChangeNotReady.selector, at));
        vm.prank(attacker);
        account.executeGuardianChange();

        // legitimate holder of B cancels inside the delay
        vm.expectEmit(false, false, false, false, address(account));
        emit GuardianRecovery.GuardiansChangeCancelled();
        _asEntryPoint();
        account.cancelGuardianChange();

        vm.warp(at + 30 days);
        vm.expectRevert(GuardianRecovery.NoGuardianChangePending.selector);
        account.executeGuardianChange();
        (address[] memory gs, uint8 t) = account.getGuardians();
        assertEq(gs, _arr(g1, g2, g3));
        assertEq(t, 2);
        assertFalse(account.isGuardian(attacker));
    }

    function test_StolenPasskey_UncancelledChangeAppliesOnlyAfterDelay() public {
        _stolenSetup();
        uint64 at = _attackerQueue();
        vm.warp(at);
        account.executeGuardianChange();
        assertTrue(account.isGuardian(attacker)); // the timelock window is the defence
        assertFalse(account.isGuardian(g1));
        assertEq(account.guardianChangeDelay(), 1 days);
    }

    function test_StolenPasskey_CannotAddOrRemoveGuardiansInstantly() public {
        _stolenSetup();
        _attackerQueue();
        assertFalse(account.isGuardian(attacker));
        assertTrue(account.isGuardian(g1) && account.isGuardian(g2) && account.isGuardian(g3));
        // attacker's own address (not the entry point) has no direct route either
        address[] memory atk = _arr(attacker);
        vm.prank(attacker);
        vm.expectRevert(abi.encodeWithSelector(OZAccount.AccountUnauthorized.selector, attacker));
        account.queueGuardianChange(atk, 1, D2, D2);
        vm.prank(attacker);
        vm.expectRevert(abi.encodeWithSelector(OZAccount.AccountUnauthorized.selector, attacker));
        account.cancelGuardianChange();
    }

    function test_StolenPasskey_AttackerCannotStartRecoveryWithoutBeingGuardian() public {
        _stolenSetup();
        bytes[] memory rm = _keys(k2);
        bytes memory newKey = abi.encodePacked(attacker);
        vm.prank(attacker);
        vm.expectRevert(GuardianRecovery.NotGuardian.selector);
        account.initiateRecovery(newKey, rm);
        vm.prank(ENTRY_POINT); // even the account's own authority is not a guardian
        vm.expectRevert(GuardianRecovery.NotGuardian.selector);
        account.initiateRecovery(newKey, rm);

        uint256 deadline = block.timestamp + 1 hours;
        bytes32 d = account.initiateRecoveryDigest(attacker, newKey, rm, account.initiationNonce(attacker), deadline);
        bytes memory sig = _sign(attackerPk, d);
        vm.expectRevert(GuardianRecovery.NotGuardian.selector);
        account.initiateRecoveryBySig(attacker, newKey, rm, deadline, sig);

        // impersonating a real guardian with the attacker's signature fails
        d = account.initiateRecoveryDigest(g1, newKey, rm, account.initiationNonce(g1), deadline);
        sig = _sign(attackerPk, d);
        vm.expectRevert(GuardianRecovery.InvalidRecoverySignature.selector);
        account.initiateRecoveryBySig(g1, newKey, rm, deadline, sig);
        assertEq(account.recoveryCount(), 0);
    }

    // ================= (6) phrase-only guardian =================

    function _phraseSetup() internal {
        _setGuardians(_arr(phrase), 1, D2, 1 days);
        assertEq(phrase.balance, 0);
    }

    function _finishPhraseRecovery(uint64 at) internal {
        vm.warp(at - 1);
        vm.expectRevert(abi.encodeWithSelector(GuardianRecovery.RecoveryNotReady.selector, at));
        account.executeRecovery(1);
        vm.warp(at);
        vm.expectEmit(true, false, false, true, address(account));
        emit GuardianRecovery.RecoveryExecuted(1, k3, _keys(k1));
        vm.prank(relayer); // anyone executes
        account.executeRecovery(1);

        assertTrue(account.isSigner(k3));
        assertFalse(account.isSigner(k1));
        assertEq(account.getSignerCount(), 1);
        assertEq(_validateWith(pk3, k3), SUCCESS);
        assertEq(_validateWith(pk1, k1), FAILED); // lost passkey is dead
        assertEq(phrase.balance, 0);
    }

    function test_PhraseOnly_DirectCallRecoversLostPasskey() public {
        _phraseSetup();
        bytes[] memory rm = _keys(k1);
        uint64 at = _ts() + 1 days;
        vm.expectEmit(true, true, false, true, address(account));
        emit GuardianRecovery.RecoveryInitiated(1, phrase, k3, rm, at);
        vm.prank(phrase);
        account.initiateRecovery(k3, rm);
        _finishPhraseRecovery(at);
    }

    function test_PhraseOnly_GaslessInitiateBySigRecoversLostPasskey() public {
        _phraseSetup();
        bytes[] memory rm = _keys(k1);
        uint256 deadline = block.timestamp + 1 hours;
        uint256 nonce = account.initiationNonce(phrase);
        assertEq(nonce, 0);
        bytes memory sig = _sign(phrasePk, account.initiateRecoveryDigest(phrase, k3, rm, nonce, deadline));
        uint64 at = _ts() + 1 days;

        vm.expectEmit(true, true, false, true, address(account));
        emit GuardianRecovery.RecoveryInitiated(1, phrase, k3, rm, at);
        vm.prank(relayer, relayer);
        uint256 id = account.initiateRecoveryBySig(phrase, k3, rm, deadline, sig);
        assertEq(id, 1);
        assertTrue(account.hasSupported(1, phrase));
        assertEq(account.initiationNonce(phrase), 1);
        assertEq(phrase.balance, 0);
        _finishPhraseRecovery(at);
    }

    function test_PhraseOnly_RemovalOfOnlySignerWorksBecauseAddComesFirst() public {
        _phraseSetup();
        assertEq(account.getSignerCount(), 1);
        _initiate(phrase, k3, _keys(k1));
        skip(1 days);
        account.executeRecovery(1); // would revert if k1 were removed before k3 was added
        assertEq(account.getSignerCount(), 1);
        assertTrue(account.isSigner(k3));
    }

    // ================= (8) removed guardian =================

    function test_RemovedGuardianCannotSupportAndExecutedChangeCancelsRecovery() public {
        _setGuardians(_arr(g1, g2, g3), 2);
        _initiate(g1, k3, _keys());
        assertEq(account.getRecovery(1).approvals, 1);

        address[] memory next = _arr(g1, g2);
        vm.prank(ENTRY_POINT);
        account.queueGuardianChange(next, 2, D2, D2);
        skip(D2);

        vm.expectEmit(true, true, false, true, address(account));
        emit GuardianRecovery.RecoveryCancelled(1, address(account));
        vm.expectEmit(false, false, false, true, address(account));
        emit GuardianRecovery.GuardiansChangeExecuted(next, 2, D2, D2);
        account.executeGuardianChange();

        assertFalse(account.getRecovery(1).active);
        assertFalse(account.isGuardian(g3));
        assertTrue(account.hasSupported(1, g1)); // history retained
        vm.prank(g3);
        vm.expectRevert(GuardianRecovery.NotGuardian.selector);
        account.supportRecovery(1);

        uint256 deadline = block.timestamp + 1 hours;
        bytes memory sig = _sign(gpk3, account.supportRecoveryDigest(g3, 1, deadline));
        vm.expectRevert(GuardianRecovery.NotGuardian.selector);
        account.supportRecoveryBySig(g3, 1, deadline, sig);

        bytes[] memory none = _keys();
        vm.prank(g3);
        vm.expectRevert(GuardianRecovery.NotGuardian.selector);
        account.initiateRecovery(k3, none);

        vm.expectRevert(GuardianRecovery.NoActiveRecovery.selector);
        account.executeRecovery(1);
        // ids keep advancing after cancellation
        assertEq(_initiate(g2, k3, none), 2);
    }

    // ================= existing behaviour unchanged =================

    function test_ExistingAccountFunctionsStillWork() public {
        // signer management
        _addSignerEP(k2);
        assertEq(account.getSignerCount(), 2);
        _asEntryPoint();
        account.setThreshold(2);
        assertEq(account.threshold(), 2);
        _asEntryPoint();
        account.setThreshold(1);
        _removeSignerEP(k2);
        assertEq(account.getSignerCount(), 1);
        assertFalse(account.isSigner(k2));

        // execute / executeBatch
        usdc.mint(address(account), 100e6);
        vm.deal(address(account), 2 ether);
        _asEntryPoint();
        account.execute(address(usdc), 0, abi.encodeCall(usdc.transfer, (bob, 40e6)));
        assertEq(usdc.balanceOf(bob), 40e6);
        BillfoldAccount.Call[] memory calls = new BillfoldAccount.Call[](2);
        calls[0] = BillfoldAccount.Call(alice, 1 ether, "");
        calls[1] = BillfoldAccount.Call(address(usdc), 0, abi.encodeCall(usdc.transfer, (alice, 10e6)));
        _asEntryPoint();
        account.executeBatch(calls);
        assertEq(alice.balance, 1 ether);
        assertEq(usdc.balanceOf(alice), 10e6);

        // userOp validation
        assertEq(_validateWith(pk1, k1), SUCCESS);
        assertEq(_validateWith(pk2, k2), FAILED);
    }

    function test_FactoryCreateAccountAndGetAddressUnchanged() public {
        assertEq(factory.getAddress(qx1, qy1, SALT), address(account));
        assertEq(address(factory.createAccount(qx1, qy1, SALT)), address(account)); // idempotent
        address other = factory.getAddress(qx1, qy1, bytes32(uint256(2)));
        assertTrue(other != address(account));
        assertEq(address(factory.createAccount(qx1, qy1, bytes32(uint256(2)))), other);
        assertEq(BillfoldAccount(payable(other)).getSignerCount(), 1);
        assertEq(BillfoldAccount(payable(other)).guardianChangeDelay(), 2 days);
    }
}
