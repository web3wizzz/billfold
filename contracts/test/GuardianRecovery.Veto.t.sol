// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Account as OZAccount} from "@openzeppelin/contracts/account/Account.sol";
import {BillfoldAccount} from "../BillfoldAccount.sol";
import {GuardianRecovery} from "../GuardianRecovery.sol";
import {GuardianRecoveryTestBase} from "./GuardianRecovery.Base.t.sol";

/// @dev Single-signer vetoes. Account: passkeys A (k1/pk1) and B (k2/pk2), account threshold 2; guardians g1,g2,g3 (2-of-3).
contract GuardianRecoveryVetoTest is GuardianRecoveryTestBase {
    uint256 internal deadline;
    uint256 internal eoaPk = 0xE0A;
    bytes internal eoaKey;

    function setUp() public override {
        super.setUp();
        _addSignerEP(k2);
        _asEntryPoint();
        account.setThreshold(2);
        _setGuardians(_arr(g1, g2, g3), 2);
        deadline = block.timestamp + 30 days;
        eoaKey = abi.encodePacked(vm.addr(eoaPk));
    }

    // ---------- helpers ----------

    function _passkeySig(uint256 pk, bytes32 digest) internal view returns (bytes memory) {
        return _webauthn(pk, digest, UP_UV);
    }

    function _recSigPk(uint256 pk, uint256 id, uint256 dl) internal view returns (bytes memory) {
        return _passkeySig(pk, account.cancelRecoveryDigest(id, dl));
    }

    function _gcSigPk(uint256 pk, uint256 nonce, uint256 dl) internal view returns (bytes memory) {
        return _passkeySig(pk, account.cancelGuardianChangeDigest(nonce, dl));
    }

    function _reach() internal returns (uint256 id) {
        id = _initiate(g1, k3, _keys());
        _support(g2, id);
    }

    function _queueChange() internal returns (uint256 nonce) {
        vm.prank(ENTRY_POINT);
        account.queueGuardianChange(_arr(attacker), 1, D2, D2);
        nonce = account.guardianChangeNonce();
    }

    function _pending() internal view returns (bool) {
        return account.getPendingGuardianChange().executableAt != 0;
    }

    function _wrap2(bytes memory ka, bytes memory sa, bytes memory kb, bytes memory sb)
        internal pure returns (bytes memory)
    {
        bytes[] memory signers = new bytes[](2);
        bytes[] memory sigs = new bytes[](2);
        bool swap = keccak256(ka) > keccak256(kb);
        signers[0] = swap ? kb : ka;
        sigs[0] = swap ? sb : sa;
        signers[1] = swap ? ka : kb;
        sigs[1] = swap ? sa : sb;
        return abi.encode(signers, sigs);
    }

    function _domainSeparator(address verifyingContract) internal view returns (bytes32) {
        return keccak256(
            abi.encode(
                keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)"),
                keccak256("BillfoldAccount"),
                keccak256("1"),
                block.chainid,
                verifyingContract
            )
        );
    }

    function _typed(address vc, bytes32 structHash) internal view returns (bytes32) {
        return keccak256(abi.encodePacked("\x19\x01", _domainSeparator(vc), structHash));
    }

    // ================= (6) digests =================

    function test_Digests_MatchIndependentEip712() public view {
        bytes32 recTh = keccak256("CancelRecovery(uint256 recoveryId,uint256 deadline)");
        bytes32 gcTh = keccak256("CancelGuardianChange(uint256 changeNonce,uint256 deadline)");
        assertEq(
            account.cancelRecoveryDigest(7, deadline),
            _typed(address(account), keccak256(abi.encode(recTh, uint256(7), deadline)))
        );
        assertEq(
            account.cancelGuardianChangeDigest(3, deadline),
            _typed(address(account), keccak256(abi.encode(gcTh, uint256(3), deadline)))
        );
    }

    function test_Digests_BindIdNonceDeadlineChainAndAccount() public {
        bytes32 r = account.cancelRecoveryDigest(1, deadline);
        assertTrue(r != account.cancelRecoveryDigest(2, deadline));
        assertTrue(r != account.cancelRecoveryDigest(1, deadline + 1));
        bytes32 g = account.cancelGuardianChangeDigest(1, deadline);
        assertTrue(g != account.cancelGuardianChangeDigest(2, deadline));
        assertTrue(g != account.cancelGuardianChangeDigest(1, deadline + 1));
        assertTrue(r != g);
        assertTrue(r != account.supportRecoveryDigest(g1, 1, deadline));
        BillfoldAccount other = factory.createAccount(qx1, qy1, bytes32(uint256(2)));
        assertTrue(r != other.cancelRecoveryDigest(1, deadline));
        assertTrue(g != other.cancelGuardianChangeDigest(1, deadline));
        vm.chainId(block.chainid + 1);
        assertTrue(r != account.cancelRecoveryDigest(1, deadline));
        assertTrue(g != account.cancelGuardianChangeDigest(1, deadline));
    }

    function test_GuardianChangeNonce_IncrementsOnlyOnQueue() public {
        uint256 start = account.guardianChangeNonce(); // setUp executed one change
        assertEq(start, 1);
        assertEq(_queueChange(), start + 1);
        _asEntryPoint();
        account.cancelGuardianChange();
        assertEq(account.guardianChangeNonce(), start + 1);
        assertEq(_queueChange(), start + 2);
        skip(D2);
        account.executeGuardianChange();
        assertEq(account.guardianChangeNonce(), start + 2);
    }

    // ================= (5) single signer can veto where the threshold path cannot =================

    function test_SingleSignerB_CancelsThresholdApprovedRecovery() public {
        uint256 id = _reach();
        assertTrue(account.getRecovery(id).executableAt != 0);
        usdc.mint(address(account), 50e6);
        bytes memory sig = _recSigPk(pk2, id, deadline);

        vm.expectEmit(true, true, false, true, address(account));
        emit GuardianRecovery.RecoveryCancelled(id, relayer);
        vm.prank(relayer);
        account.cancelRecoveryBySigner(id, k2, deadline, sig);

        assertFalse(account.getRecovery(id).active);
        skip(10 days);
        vm.expectRevert(GuardianRecovery.NoActiveRecovery.selector);
        account.executeRecovery(id);
        assertFalse(account.isSigner(k3));
        assertEq(account.getSignerCount(), 2);
        assertEq(account.threshold(), 2);
        assertEq(usdc.balanceOf(address(account)), 50e6);
    }

    function test_SingleSignerB_CancelsPendingGuardianChange() public {
        uint256 nonce = _queueChange();
        assertTrue(_pending());
        bytes memory sig = _gcSigPk(pk2, nonce, deadline);

        vm.expectEmit(false, false, false, false, address(account));
        emit GuardianRecovery.GuardiansChangeCancelled();
        vm.prank(relayer);
        account.cancelGuardianChangeBySigner(k2, deadline, sig);

        assertFalse(_pending());
        skip(30 days);
        vm.expectRevert(GuardianRecovery.NoGuardianChangePending.selector);
        account.executeGuardianChange();
        assertFalse(account.isGuardian(attacker));
        assertTrue(account.isGuardian(g1) && account.isGuardian(g2) && account.isGuardian(g3));
    }

    function test_DirectCancelPathsNeedFullThreshold() public {
        uint256 id = _reach();
        _queueChange();
        // userOp path (EntryPoint -> account.cancel*): a single signature does not meet threshold 2
        assertEq(_validate(account, OP_HASH, _wrap(k2, _passkeySig(pk2, OP_HASH))), FAILED);
        assertEq(_validate(account, OP_HASH, _wrap(k1, _passkeySig(pk1, OP_HASH))), FAILED);
        // both passkeys together do
        bytes memory both = _wrap2(k1, _passkeySig(pk1, OP_HASH), k2, _passkeySig(pk2, OP_HASH));
        assertEq(_validate(account, OP_HASH, both), SUCCESS);

        // nobody else can call the direct entry points, so B alone has no direct route
        address[3] memory callers = [alice, address(this), g1];
        for (uint256 i; i < callers.length; ++i) {
            vm.prank(callers[i]);
            vm.expectRevert(abi.encodeWithSelector(OZAccount.AccountUnauthorized.selector, callers[i]));
            account.cancelRecovery(id);
            vm.prank(callers[i]);
            vm.expectRevert(abi.encodeWithSelector(OZAccount.AccountUnauthorized.selector, callers[i]));
            account.cancelGuardianChange();
        }
        assertTrue(account.getRecovery(id).active);
        assertTrue(_pending());
    }

    function test_VetoCancelsOnlyTheTargetedProposal() public {
        bytes[] memory none = _keys();
        uint256 a = _initiate(g1, k3, none);
        uint256 b = _initiate(g2, abi.encodePacked(makeAddr("n")), none);
        account.cancelRecoveryBySigner(a, k2, deadline, _recSigPk(pk2, a, deadline));
        assertFalse(account.getRecovery(a).active);
        assertTrue(account.getRecovery(b).active);
    }

    // ================= plain EOA ERC-7913 signer =================

    function test_EoaSigner_CancelsRecoveryAndGuardianChange() public {
        _addSignerEP(eoaKey);
        uint256 id = _reach();
        bytes memory sig = _sign(eoaPk, account.cancelRecoveryDigest(id, deadline));
        vm.prank(relayer);
        account.cancelRecoveryBySigner(id, eoaKey, deadline, sig);
        assertFalse(account.getRecovery(id).active);

        uint256 nonce = _queueChange();
        bytes memory gsig = _sign(eoaPk, account.cancelGuardianChangeDigest(nonce, deadline));
        vm.prank(relayer);
        account.cancelGuardianChangeBySigner(eoaKey, deadline, gsig);
        assertFalse(_pending());
    }

    // ================= invalid authorizations =================

    function test_NonSignerReverts() public {
        uint256 id = _reach();
        uint256 nonce = _queueChange();
        bytes memory attackerKey = abi.encodePacked(attacker);

        bytes memory eSig = _sign(attackerPk, account.cancelRecoveryDigest(id, deadline));
        vm.expectRevert(GuardianRecovery.InvalidSignerAuthorization.selector);
        account.cancelRecoveryBySigner(id, attackerKey, deadline, eSig);
        eSig = _sign(attackerPk, account.cancelGuardianChangeDigest(nonce, deadline));
        vm.expectRevert(GuardianRecovery.InvalidSignerAuthorization.selector);
        account.cancelGuardianChangeBySigner(attackerKey, deadline, eSig);

        // a valid passkey signature from a key that is NOT registered (k3 / pk3)
        bytes memory p3r = _recSigPk(pk3, id, deadline);
        bytes memory p3g = _gcSigPk(pk3, nonce, deadline);
        vm.expectRevert(GuardianRecovery.InvalidSignerAuthorization.selector);
        account.cancelRecoveryBySigner(id, k3, deadline, p3r);
        vm.expectRevert(GuardianRecovery.InvalidSignerAuthorization.selector);
        account.cancelGuardianChangeBySigner(k3, deadline, p3g);

        // guardians are not signers
        bytes memory gSigr = _sign(gpk1, account.cancelRecoveryDigest(id, deadline));
        vm.expectRevert(GuardianRecovery.InvalidSignerAuthorization.selector);
        account.cancelRecoveryBySigner(id, abi.encodePacked(g1), deadline, gSigr);

        assertTrue(account.getRecovery(id).active);
        assertTrue(_pending());
    }

    function test_SignatureFromWrongKeyForClaimedSignerReverts() public {
        uint256 id = _reach();
        uint256 nonce = _queueChange();
        // A's key signs but B is claimed
        bytes memory aR = _recSigPk(pk1, id, deadline);
        bytes memory aG = _gcSigPk(pk1, nonce, deadline);
        vm.expectRevert(GuardianRecovery.InvalidSignerAuthorization.selector);
        account.cancelRecoveryBySigner(id, k2, deadline, aR);
        vm.expectRevert(GuardianRecovery.InvalidSignerAuthorization.selector);
        account.cancelGuardianChangeBySigner(k2, deadline, aG);
        // garbage signature
        vm.expectRevert(GuardianRecovery.InvalidSignerAuthorization.selector);
        account.cancelRecoveryBySigner(id, k2, deadline, hex"1234");
        vm.expectRevert(GuardianRecovery.InvalidSignerAuthorization.selector);
        account.cancelGuardianChangeBySigner(k2, deadline, "");
        assertTrue(account.getRecovery(id).active);
        assertTrue(_pending());
    }

    function test_RemovedSignerCannotVeto() public {
        uint256 id = _reach();
        uint256 nonce = _queueChange();
        bytes memory rSig = _recSigPk(pk2, id, deadline);
        bytes memory gSig = _gcSigPk(pk2, nonce, deadline);
        _asEntryPoint();
        account.setThreshold(1);
        _removeSignerEP(k2);
        assertFalse(account.isSigner(k2));

        vm.expectRevert(GuardianRecovery.InvalidSignerAuthorization.selector);
        account.cancelRecoveryBySigner(id, k2, deadline, rSig);
        vm.expectRevert(GuardianRecovery.InvalidSignerAuthorization.selector);
        account.cancelGuardianChangeBySigner(k2, deadline, gSig);
        assertTrue(account.getRecovery(id).active);
        assertTrue(_pending());

        // the remaining registered signer A still can
        account.cancelRecoveryBySigner(id, k1, deadline, _recSigPk(pk1, id, deadline));
        assertFalse(account.getRecovery(id).active);
    }

    function test_TamperedRecoveryIdReverts() public {
        uint256 a = _initiate(g1, k3, _keys());
        uint256 b = _initiate(g2, abi.encodePacked(makeAddr("n")), _keys());
        bytes memory sigForA = _recSigPk(pk2, a, deadline);
        vm.expectRevert(GuardianRecovery.InvalidSignerAuthorization.selector);
        account.cancelRecoveryBySigner(b, k2, deadline, sigForA);
        assertTrue(account.getRecovery(a).active);
        assertTrue(account.getRecovery(b).active);
        // a guardian-change veto signature is not a recovery veto (distinct typehash)
        bytes memory gcSig = _gcSigPk(pk2, a, deadline);
        vm.expectRevert(GuardianRecovery.InvalidSignerAuthorization.selector);
        account.cancelRecoveryBySigner(a, k2, deadline, gcSig);
    }

    function test_StaleNonceCannotCancelLaterChange() public {
        uint256 n1 = _queueChange();
        bytes memory sig1 = _gcSigPk(pk2, n1, deadline);
        _asEntryPoint();
        account.cancelGuardianChange(); // owner cancels the first
        uint256 n2 = _queueChange();
        assertEq(n2, n1 + 1);

        vm.expectRevert(GuardianRecovery.InvalidSignerAuthorization.selector);
        account.cancelGuardianChangeBySigner(k2, deadline, sig1); // replay of the old signature
        assertTrue(_pending());

        account.cancelGuardianChangeBySigner(k2, deadline, _gcSigPk(pk2, n2, deadline));
        assertFalse(_pending());
    }

    function test_SignatureForExecutedChangeCannotCancelNextOne() public {
        uint256 n1 = _queueChange();
        bytes memory sig1 = _gcSigPk(pk2, n1, deadline);
        skip(D2);
        account.executeGuardianChange();
        vm.prank(ENTRY_POINT);
        account.queueGuardianChange(_arr(g1), 1, D2, D2);
        vm.expectRevert(GuardianRecovery.InvalidSignerAuthorization.selector);
        account.cancelGuardianChangeBySigner(k2, deadline, sig1);
        assertTrue(_pending());
    }

    function test_ExpiredDeadlineReverts_ButDeadlineEqualToNowIsValid() public {
        uint256 id = _reach();
        uint256 nonce = _queueChange();
        bytes memory rSig = _recSigPk(pk2, id, deadline);
        bytes memory gSig = _gcSigPk(pk2, nonce, deadline);

        vm.warp(deadline + 1);
        vm.expectRevert(GuardianRecovery.SignatureExpired.selector);
        account.cancelRecoveryBySigner(id, k2, deadline, rSig);
        vm.expectRevert(GuardianRecovery.SignatureExpired.selector);
        account.cancelGuardianChangeBySigner(k2, deadline, gSig);
        assertTrue(account.getRecovery(id).active);

        vm.warp(deadline);
        account.cancelRecoveryBySigner(id, k2, deadline, rSig);
        account.cancelGuardianChangeBySigner(k2, deadline, gSig);
        assertFalse(account.getRecovery(id).active);
        assertFalse(_pending());
    }

    function test_TamperedDeadlineReverts() public {
        uint256 id = _reach();
        uint256 nonce = _queueChange();
        bytes memory rs = _recSigPk(pk2, id, deadline);
        bytes memory gs = _gcSigPk(pk2, nonce, deadline);
        vm.expectRevert(GuardianRecovery.InvalidSignerAuthorization.selector);
        account.cancelRecoveryBySigner(id, k2, deadline + 1, rs);
        vm.expectRevert(GuardianRecovery.InvalidSignerAuthorization.selector);
        account.cancelGuardianChangeBySigner(k2, deadline + 1, gs);
    }

    function test_VetoOfVoidUnknownOrExecutedProposalReverts() public {
        bytes[] memory none = _keys();
        uint256 older = _initiate(g3, abi.encodePacked(makeAddr("n")), none);
        uint256 p = _reach();
        skip(D2);
        account.executeRecovery(p); // voids `older`
        uint256[4] memory ids = [p, older, uint256(0), uint256(42)];
        for (uint256 i; i < ids.length; ++i) {
            bytes memory sig = _recSigPk(pk2, ids[i], deadline);
            vm.expectRevert(GuardianRecovery.NoActiveRecovery.selector);
            account.cancelRecoveryBySigner(ids[i], k2, deadline, sig);
        }
        // nothing pending
        bytes memory gSig = _gcSigPk(pk2, account.guardianChangeNonce(), deadline);
        vm.expectRevert(GuardianRecovery.NoGuardianChangePending.selector);
        account.cancelGuardianChangeBySigner(k2, deadline, gSig);
    }

    function test_VetoSignatureReplayAfterSuccessReverts() public {
        uint256 id = _reach();
        bytes memory sig = _recSigPk(pk2, id, deadline);
        account.cancelRecoveryBySigner(id, k2, deadline, sig);
        vm.expectRevert(GuardianRecovery.NoActiveRecovery.selector);
        account.cancelRecoveryBySigner(id, k2, deadline, sig);

        uint256 nonce = _queueChange();
        bytes memory gSig = _gcSigPk(pk2, nonce, deadline);
        account.cancelGuardianChangeBySigner(k2, deadline, gSig);
        vm.expectRevert(GuardianRecovery.NoGuardianChangePending.selector);
        account.cancelGuardianChangeBySigner(k2, deadline, gSig);
    }

    function test_VetoSignatureForAnotherAccountReverts() public {
        BillfoldAccount other = factory.createAccount(qx1, qy1, bytes32(uint256(2)));
        _setGuardiansOn(other, _arr(g1, g2), 1, D2, D2);
        vm.prank(g1);
        uint256 id = other.initiateRecovery(k3, _keys());
        // `other` has only signer A (k1); a signature over `account`'s digest does not authorize it
        bytes memory wrong = _recSigPk(pk1, id, deadline);
        vm.expectRevert(GuardianRecovery.InvalidSignerAuthorization.selector);
        other.cancelRecoveryBySigner(id, k1, deadline, wrong);
        bytes memory good = _passkeySig(pk1, other.cancelRecoveryDigest(id, deadline));
        other.cancelRecoveryBySigner(id, k1, deadline, good);
        assertFalse(other.getRecovery(id).active);
    }
}
