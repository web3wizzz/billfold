// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Account as OZAccount} from "@openzeppelin/contracts/account/Account.sol";
import {IEntryPoint} from "@openzeppelin/contracts/interfaces/draft-IERC4337.sol";
import {IERC20Errors} from "@openzeppelin/contracts/interfaces/draft-IERC6093.sol";
import {MultiSignerERC7913} from "@openzeppelin/contracts/utils/cryptography/signers/MultiSignerERC7913.sol";
import {BillfoldAccount} from "../BillfoldAccount.sol";
import {BillfoldAccountFactory} from "../BillfoldAccountFactory.sol";
import {SubscriptionManager} from "../SubscriptionManager.sol";
import {BillfoldAccountTestBase} from "./BillfoldAccount.Base.t.sol";

contract BillfoldAccountTest is BillfoldAccountTestBase {
    bytes32 internal constant OP_HASH = keccak256("userOpHash");
    bytes1 internal constant UP_UV = 0x05;

    // ---------- init ----------

    function test_InitialState() public view {
        assertEq(address(account.entryPoint()), ENTRY_POINT);
        assertEq(account.getSignerCount(), 1);
        assertEq(account.threshold(), 1);
        assertTrue(account.isSigner(_key1()));
        assertFalse(account.isSigner(_key2()));
    }

    function test_ConstructorRejectsZeroEntryPoint() public {
        bytes[] memory signers = new bytes[](1);
        signers[0] = _key1();
        vm.expectRevert(BillfoldAccount.InvalidEntryPoint.selector);
        new BillfoldAccount(IEntryPoint(address(0)), signers, 1);
    }

    function test_AccountAcceptsNativeValue() public {
        vm.deal(alice, 1 ether);
        vm.prank(alice);
        (bool ok,) = address(account).call{value: 1 ether}("");
        assertTrue(ok);
        assertEq(address(account).balance, 1 ether);
    }

    // ---------- validateUserOp ----------

    function test_ValidateUserOpGoodSignatureSucceeds() public {
        bytes memory sig = _wrap(_key1(), _webauthn(pk1, OP_HASH, UP_UV));
        assertEq(_validate(account, OP_HASH, sig), SUCCESS);
    }

    function test_ValidateUserOpWrongKeyFails() public {
        // signed by pk2 but claims to be signer 1
        bytes memory sig = _wrap(_key1(), _webauthn(pk2, OP_HASH, UP_UV));
        assertEq(_validate(account, OP_HASH, sig), FAILED);
    }

    function test_ValidateUserOpUnauthorizedSignerFails() public {
        // valid assertion from pk2, but pk2 is not a registered signer
        bytes memory sig = _wrap(_key2(), _webauthn(pk2, OP_HASH, UP_UV));
        assertEq(_validate(account, OP_HASH, sig), FAILED);
    }

    function test_ValidateUserOpTamperedHashFails() public {
        bytes memory sig = _wrap(_key1(), _webauthn(pk1, OP_HASH, UP_UV));
        assertEq(_validate(account, keccak256("other op"), sig), FAILED);
    }

    function test_ValidateUserOpMissingUserVerifiedFlagFails() public {
        bytes memory sig = _wrap(_key1(), _webauthn(pk1, OP_HASH, 0x01)); // UP only
        assertEq(_validate(account, OP_HASH, sig), FAILED);
    }

    function test_ValidateUserOpEmptySignatureFails() public {
        assertEq(_validate(account, OP_HASH, ""), FAILED);
    }

    function test_ValidateUserOpNoSignersFails() public {
        bytes memory sig = abi.encode(new bytes[](0), new bytes[](0));
        assertEq(_validate(account, OP_HASH, sig), FAILED);
    }

    function test_ValidateUserOpPaysPrefundToEntryPoint() public {
        vm.deal(address(account), 1 ether);
        bytes memory sig = _wrap(_key1(), _webauthn(pk1, OP_HASH, UP_UV));
        vm.deal(ENTRY_POINT, 0);
        vm.prank(ENTRY_POINT);
        uint256 res = account.validateUserOp(_userOp(address(account), sig), OP_HASH, 0.1 ether);
        assertEq(res, SUCCESS);
        assertEq(ENTRY_POINT.balance, 0.1 ether);
    }

    function test_ValidateUserOpOnlyEntryPoint() public {
        bytes memory sig = _wrap(_key1(), _webauthn(pk1, OP_HASH, UP_UV));
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(OZAccount.AccountUnauthorized.selector, alice));
        account.validateUserOp(_userOp(address(account), sig), OP_HASH, 0);
    }

    // ---------- access control ----------

    function test_NonEntryPointCannotCallPrivilegedFunctions() public {
        bytes[] memory keys = new bytes[](1);
        keys[0] = _key2();
        BillfoldAccount.Call[] memory calls = new BillfoldAccount.Call[](0);
        bytes memory err = abi.encodeWithSelector(OZAccount.AccountUnauthorized.selector, alice);

        vm.startPrank(alice);
        vm.expectRevert(err);
        account.execute(bob, 0, "");
        vm.expectRevert(err);
        account.executeBatch(calls);
        vm.expectRevert(err);
        account.addSigners(keys);
        vm.expectRevert(err);
        account.removeSigners(keys);
        vm.expectRevert(err);
        account.setThreshold(1);
        vm.stopPrank();
    }

    // ---------- execute ----------

    function test_ExecuteTransfersTokens() public {
        usdc.mint(address(account), 100e6);
        _asEntryPoint();
        account.execute(address(usdc), 0, abi.encodeCall(usdc.transfer, (bob, 40e6)));
        assertEq(usdc.balanceOf(bob), 40e6);
        assertEq(usdc.balanceOf(address(account)), 60e6);
    }

    function test_ExecuteSendsNativeValueToEoa() public {
        vm.deal(address(account), 2 ether);
        _asEntryPoint();
        account.execute(bob, 1 ether, "");
        assertEq(bob.balance, 1 ether);
    }

    function test_ExecuteBubblesRevertData() public {
        _asEntryPoint();
        vm.expectRevert(
            abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, address(account), 0, 1e6)
        );
        account.execute(address(usdc), 0, abi.encodeCall(usdc.transfer, (bob, 1e6)));
    }

    function test_ExecuteBatchApproveAndSubscribe() public {
        uint256 planId_;
        vm.prank(merchant);
        planId_ = sm.createPlan(address(usdc), 10e6, 30 days);
        usdc.mint(address(account), 100e6);

        BillfoldAccount.Call[] memory calls = new BillfoldAccount.Call[](2);
        calls[0] = BillfoldAccount.Call(address(usdc), 0, abi.encodeCall(usdc.approve, (address(sm), type(uint256).max)));
        calls[1] = BillfoldAccount.Call(address(sm), 0, abi.encodeCall(sm.subscribe, (planId_)));
        _asEntryPoint();
        account.executeBatch(calls);

        assertEq(usdc.allowance(address(account), address(sm)), type(uint256).max);
        uint256 subId = sm.subscriptionOf(address(account), planId_);
        assertTrue(subId != 0);
        assertEq(sm.getSubscription(subId).subscriber, address(account));

        assertTrue(sm.charge(subId));
        assertEq(usdc.balanceOf(merchant), 10e6);
        assertEq(usdc.balanceOf(address(account)), 90e6);
    }

    function test_ExecuteBatchIsAtomicWhenOneCallFails() public {
        usdc.mint(address(account), 100e6);
        BillfoldAccount.Call[] memory calls = new BillfoldAccount.Call[](2);
        calls[0] = BillfoldAccount.Call(address(usdc), 0, abi.encodeCall(usdc.transfer, (bob, 10e6)));
        calls[1] = BillfoldAccount.Call(address(usdc), 0, abi.encodeCall(usdc.transfer, (bob, 1_000e6))); // fails

        _asEntryPoint();
        vm.expectRevert(
            abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, address(account), 90e6, 1_000e6)
        );
        account.executeBatch(calls);

        assertEq(usdc.balanceOf(bob), 0);
        assertEq(usdc.balanceOf(address(account)), 100e6);
    }

    function test_ExecuteBatchNativeAndTokenMixed() public {
        vm.deal(address(account), 1 ether);
        usdc.mint(address(account), 5e6);
        BillfoldAccount.Call[] memory calls = new BillfoldAccount.Call[](2);
        calls[0] = BillfoldAccount.Call(bob, 0.5 ether, "");
        calls[1] = BillfoldAccount.Call(address(usdc), 0, abi.encodeCall(usdc.transfer, (bob, 5e6)));
        _asEntryPoint();
        account.executeBatch(calls);
        assertEq(bob.balance, 0.5 ether);
        assertEq(usdc.balanceOf(bob), 5e6);
    }

    // ---------- signer management ----------

    function test_AddSignersByEntryPoint() public {
        bytes[] memory keys = new bytes[](1);
        keys[0] = _key2();
        _asEntryPoint();
        account.addSigners(keys);
        assertTrue(account.isSigner(_key2()));
        assertEq(account.getSignerCount(), 2);

        // the new signer can now authorise a user op
        bytes memory sig = _wrap(_key2(), _webauthn(pk2, OP_HASH, UP_UV));
        assertEq(_validate(account, OP_HASH, sig), SUCCESS);
    }

    function test_AddExistingSignerReverts() public {
        bytes[] memory keys = new bytes[](1);
        keys[0] = _key1();
        _asEntryPoint();
        vm.expectRevert(abi.encodeWithSelector(MultiSignerERC7913.MultiSignerERC7913AlreadyExists.selector, keys[0]));
        account.addSigners(keys);
    }

    function test_RemoveSignerRevokesItsAuthority() public {
        bytes[] memory add = new bytes[](1);
        add[0] = _key2();
        _asEntryPoint();
        account.addSigners(add);

        bytes[] memory rem = new bytes[](1);
        rem[0] = _key1();
        _asEntryPoint();
        account.removeSigners(rem);

        assertFalse(account.isSigner(_key1()));
        assertEq(account.getSignerCount(), 1);
        bytes memory oldSig = _wrap(_key1(), _webauthn(pk1, OP_HASH, UP_UV));
        assertEq(_validate(account, OP_HASH, oldSig), FAILED);
    }

    function test_LastSignerCannotBeRemoved() public {
        bytes[] memory rem = new bytes[](1);
        rem[0] = _key1();
        _asEntryPoint();
        vm.expectRevert(
            abi.encodeWithSelector(MultiSignerERC7913.MultiSignerERC7913UnreachableThreshold.selector, uint64(0), uint64(1))
        );
        account.removeSigners(rem);
        assertEq(account.getSignerCount(), 1);
        assertTrue(account.isSigner(_key1()));
    }

    function test_RemoveNonexistentSignerReverts() public {
        bytes[] memory rem = new bytes[](1);
        rem[0] = _key2();
        _asEntryPoint();
        vm.expectRevert(abi.encodeWithSelector(MultiSignerERC7913.MultiSignerERC7913NonexistentSigner.selector, rem[0]));
        account.removeSigners(rem);
    }

    function test_SetThresholdBounds() public {
        _asEntryPoint();
        vm.expectRevert(MultiSignerERC7913.MultiSignerERC7913ZeroThreshold.selector);
        account.setThreshold(0);
        _asEntryPoint();
        vm.expectRevert(
            abi.encodeWithSelector(MultiSignerERC7913.MultiSignerERC7913UnreachableThreshold.selector, uint64(1), uint64(2))
        );
        account.setThreshold(2);
    }

    function test_AccountCanManageSignersViaSelfCall() public {
        bytes[] memory keys = new bytes[](1);
        keys[0] = _key2();
        _asEntryPoint();
        account.execute(address(account), 0, abi.encodeCall(account.addSigners, (keys)));
        assertTrue(account.isSigner(_key2()));
    }

    // ---------- factory ----------

    function test_FactoryCreateAccountMatchesGetAddress() public {
        address predicted = factory.getAddress(qx2, qy2, SALT);
        assertEq(predicted.code.length, 0);
        vm.expectEmit(true, false, false, true, address(factory));
        emit BillfoldAccountFactory.AccountCreated(predicted, qx2, qy2, SALT);
        BillfoldAccount a = factory.createAccount(qx2, qy2, SALT);
        assertEq(address(a), predicted);
        assertTrue(a.isSigner(_key2()));
        assertEq(a.getSignerCount(), 1);
        assertEq(address(a.entryPoint()), ENTRY_POINT);
    }

    function test_FactoryExistingAccountMatchesGetAddress() public view {
        assertEq(address(account), factory.getAddress(qx1, qy1, SALT));
    }

    function test_FactoryCreateAccountIsIdempotent() public {
        vm.recordLogs();
        vm.prank(alice);
        BillfoldAccount again = factory.createAccount(qx1, qy1, SALT);
        assertEq(address(again), address(account));
        assertEq(vm.getRecordedLogs().length, 0); // no second AccountCreated
        assertEq(account.getSignerCount(), 1);
    }

    function test_FactoryDifferentSaltOrKeyGivesDifferentAddress() public view {
        address base = factory.getAddress(qx1, qy1, SALT);
        assertTrue(base != factory.getAddress(qx1, qy1, bytes32(uint256(2))));
        assertTrue(base != factory.getAddress(qx2, qy2, SALT));
    }

    function test_FactoryAccountOwnershipIndependentOfCaller() public {
        vm.prank(alice);
        BillfoldAccount a = factory.createAccount(qx2, qy2, SALT);
        assertTrue(a.isSigner(_key2()));
        assertFalse(a.isSigner(abi.encodePacked(alice)));
    }

    function test_FactorySignerKeyEncoding() public view {
        assertEq(factory.signerKey(qx1, qy1), abi.encodePacked(factory.webAuthnVerifier(), qx1, qy1));
        assertTrue(factory.webAuthnVerifier().code.length > 0);
    }

    function test_FactoryConstructorRejectsZeroEntryPoint() public {
        vm.expectRevert(BillfoldAccountFactory.InvalidEntryPoint.selector);
        new BillfoldAccountFactory(IEntryPoint(address(0)));
    }

    function test_CreatedAccountFlowEndToEndFromCounterfactual() public {
        // fresh account created for passkey 2 can validate and execute
        BillfoldAccount a = factory.createAccount(qx2, qy2, bytes32(uint256(77)));
        bytes memory sig = _wrap(_key2(), _webauthn(pk2, OP_HASH, UP_UV));
        assertEq(_validate(a, OP_HASH, sig), SUCCESS);
        // signature of a different account's key is not accepted
        assertEq(_validate(a, OP_HASH, _wrap(_key1(), _webauthn(pk1, OP_HASH, UP_UV))), FAILED);
    }
}
