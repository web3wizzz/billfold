// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {BillfoldAccount} from "../BillfoldAccount.sol";
import {GuardianRecovery} from "../GuardianRecovery.sol";
import {GuardianRecoveryTestBase} from "./GuardianRecovery.Base.t.sol";

/// @dev EIP-712 relayed guardian signatures. Guardians: g1 (EOA), cg (ERC-1271 contract), g3 (EOA); threshold 2.
contract GuardianRecoveryEip712Test is GuardianRecoveryTestBase {
    uint256 internal deadline;

    function setUp() public override {
        super.setUp();
        _setGuardians(_arr(g1, address(cg), g3), 2);
        deadline = block.timestamp + 1 hours;
    }

    // ---------- independent EIP-712 computation ----------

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

    function _typed(address verifyingContract, bytes32 structHash) internal view returns (bytes32) {
        return keccak256(abi.encodePacked("\x19\x01", _domainSeparator(verifyingContract), structHash));
    }

    function _initStructHash(
        address guardian, bytes memory newSigner, bytes[] memory rm, uint256 nonce, uint256 dl
    ) internal pure returns (bytes32) {
        bytes memory packed;
        for (uint256 i; i < rm.length; ++i) {
            packed = bytes.concat(packed, keccak256(rm[i]));
        }
        return keccak256(
            abi.encode(
                keccak256(
                    "InitiateRecovery(address guardian,bytes newSigner,bytes[] removeSigners,uint256 nonce,uint256 deadline)"
                ),
                guardian,
                keccak256(newSigner),
                keccak256(packed),
                nonce,
                dl
            )
        );
    }

    function _supportStructHash(address guardian, uint256 id, uint256 dl) internal pure returns (bytes32) {
        return keccak256(
            abi.encode(
                keccak256("SupportRecovery(address guardian,uint256 recoveryId,uint256 deadline)"), guardian, id, dl
            )
        );
    }

    function _initSig(uint256 pk, address guardian, bytes memory ns, bytes[] memory rm, uint256 nonce, uint256 dl)
        internal view returns (bytes memory)
    {
        return _sign(pk, account.initiateRecoveryDigest(guardian, ns, rm, nonce, dl));
    }

    // ---------- digests ----------

    function test_Digests_MatchIndependentEip712() public {
        (, string memory name, string memory version, uint256 chainId, address vc,,) = account.eip712Domain();
        assertEq(name, "BillfoldAccount");
        assertEq(version, "1");
        assertEq(chainId, block.chainid);
        assertEq(vc, address(account));

        bytes[] memory none = _keys();
        bytes[] memory one = _keys(k1);
        bytes[] memory two = _keys(k1, k2);
        bytes[][3] memory lists = [none, one, two];
        for (uint256 i; i < 3; ++i) {
            bytes32 expected = _typed(address(account), _initStructHash(g1, k3, lists[i], 7, deadline));
            assertEq(account.initiateRecoveryDigest(g1, k3, lists[i], 7, deadline), expected);
        }
        assertEq(
            account.supportRecoveryDigest(g3, 5, deadline), _typed(address(account), _supportStructHash(g3, 5, deadline))
        );
    }

    function test_Digests_DifferentPerAccountChainAndField() public {
        bytes[] memory none = _keys();
        bytes32 base = account.supportRecoveryDigest(g1, 1, deadline);
        assertTrue(base != account.supportRecoveryDigest(g3, 1, deadline));
        assertTrue(base != account.supportRecoveryDigest(g1, 2, deadline));
        assertTrue(base != account.supportRecoveryDigest(g1, 1, deadline + 1));
        bytes32 ib = account.initiateRecoveryDigest(g1, k3, none, 1, deadline);
        assertTrue(ib != account.initiateRecoveryDigest(g1, k2, none, 1, deadline));
        assertTrue(ib != account.initiateRecoveryDigest(g1, k3, _keys(k1), 1, deadline));
        assertTrue(ib != account.initiateRecoveryDigest(g1, k3, none, 2, deadline));
        assertTrue(ib != account.initiateRecoveryDigest(g3, k3, none, 1, deadline));
        assertTrue(ib != account.initiateRecoveryDigest(g1, k3, none, 1, deadline + 1));
        vm.chainId(block.chainid + 1);
        assertTrue(base != account.supportRecoveryDigest(g1, 1, deadline));
    }

    // ---------- valid signatures ----------

    function test_ValidEoaInitiateSignature() public {
        bytes[] memory rm = _keys(k1);
        bytes memory sig = _initSig(gpk1, g1, k3, rm, 0, deadline);
        vm.expectEmit(true, true, false, true, address(account));
        emit GuardianRecovery.RecoveryInitiated(1, g1, k3, rm, 0);
        vm.prank(relayer);
        assertEq(account.initiateRecoveryBySig(g1, k3, rm, deadline, sig), 1);
        assertTrue(account.hasSupported(1, g1));
        assertEq(account.getRecovery(1).approvals, 1);
    }

    function test_ValidErc1271InitiateAndSupportSignatures() public {
        bytes[] memory none = _keys();
        bytes memory sig = _initSig(cgOwnerPk, address(cg), k3, none, 0, deadline);
        vm.prank(relayer);
        account.initiateRecoveryBySig(address(cg), k3, none, deadline, sig);
        assertTrue(account.hasSupported(1, address(cg)));

        bytes memory sup = _sign(gpk1, account.supportRecoveryDigest(g1, 1, deadline));
        uint64 at = _ts() + D2;
        vm.expectEmit(true, true, false, true, address(account));
        emit GuardianRecovery.RecoverySupported(1, g1, 2, at);
        vm.prank(relayer);
        account.supportRecoveryBySig(g1, 1, deadline, sup);
        assertEq(account.getRecovery(1).executableAt, at);
    }

    function test_ValidErc1271SupportSignature() public {
        _initiate(g1, k3, _keys());
        bytes memory sup = _sign(cgOwnerPk, account.supportRecoveryDigest(address(cg), 1, deadline));
        vm.prank(relayer);
        account.supportRecoveryBySig(address(cg), 1, deadline, sup);
        assertTrue(account.hasSupported(1, address(cg)));
        assertTrue(account.getRecovery(1).executableAt != 0);
    }

    // ---------- expiry ----------

    function test_ExpiredDeadlineReverts_ButDeadlineEqualToNowIsValid() public {
        bytes[] memory none = _keys();
        bytes memory sig = _initSig(gpk1, g1, k3, none, 0, deadline);
        vm.warp(deadline + 1);
        vm.expectRevert(GuardianRecovery.SignatureExpired.selector);
        account.initiateRecoveryBySig(g1, k3, none, deadline, sig);

        _initiate(g3, k3, none);
        bytes memory sup = _sign(gpk1, account.supportRecoveryDigest(g1, 1, deadline));
        vm.expectRevert(GuardianRecovery.SignatureExpired.selector);
        account.supportRecoveryBySig(g1, 1, deadline, sup);

        vm.warp(deadline);
        account.supportRecoveryBySig(g1, 1, deadline, sup);
        assertTrue(account.hasSupported(1, g1));
    }

    // ---------- invalid signatures ----------

    function test_WrongSignerReverts() public {
        bytes[] memory none = _keys();
        bytes memory sig = _initSig(gpk3, g1, k3, none, 0, deadline); // g3's key claims to be g1
        vm.expectRevert(GuardianRecovery.InvalidRecoverySignature.selector);
        account.initiateRecoveryBySig(g1, k3, none, deadline, sig);

        _initiate(g3, k3, none);
        bytes memory sup = _sign(gpk3, account.supportRecoveryDigest(g1, 1, deadline));
        vm.expectRevert(GuardianRecovery.InvalidRecoverySignature.selector);
        account.supportRecoveryBySig(g1, 1, deadline, sup);
        // ERC-1271 guardian rejects a signature from another key, and malformed signatures
        bytes memory bad = _sign(gpk1, account.supportRecoveryDigest(address(cg), 1, deadline));
        vm.expectRevert(GuardianRecovery.InvalidRecoverySignature.selector);
        account.supportRecoveryBySig(address(cg), 1, deadline, bad);
        vm.expectRevert(GuardianRecovery.InvalidRecoverySignature.selector);
        account.supportRecoveryBySig(g1, 1, deadline, hex"1234");
    }

    function test_TamperedFieldsRevert() public {
        bytes[] memory rm = _keys(k1);
        bytes memory sig = _initSig(gpk1, g1, k3, rm, 0, deadline);
        bytes memory otherSigner = abi.encodePacked(makeAddr("tamper"));
        vm.expectRevert(GuardianRecovery.InvalidRecoverySignature.selector);
        account.initiateRecoveryBySig(g1, otherSigner, rm, deadline, sig); // tampered newSigner
        vm.expectRevert(GuardianRecovery.InvalidRecoverySignature.selector);
        account.initiateRecoveryBySig(g1, k3, _keys(), deadline, sig); // tampered removeSigners
        vm.expectRevert(GuardianRecovery.InvalidRecoverySignature.selector);
        account.initiateRecoveryBySig(g1, k3, rm, deadline + 1, sig); // tampered deadline
        // sanity: untampered still valid
        account.initiateRecoveryBySig(g1, k3, rm, deadline, sig);
    }

    function test_WrongNonceOrRecoveryIdReverts() public {
        bytes[] memory none = _keys();
        bytes memory sig = _initSig(gpk1, g1, k3, none, 2, deadline); // g1's nonce is 0, not 2
        vm.expectRevert(GuardianRecovery.InvalidRecoverySignature.selector);
        account.initiateRecoveryBySig(g1, k3, none, deadline, sig);

        _initiate(g3, k3, none);
        bytes memory sup = _sign(gpk1, account.supportRecoveryDigest(g1, 2, deadline));
        vm.expectRevert(GuardianRecovery.InvalidRecoverySignature.selector);
        account.supportRecoveryBySig(g1, 1, deadline, sup); // signed for id 2 but submitted for id 1
    }

    function test_NonGuardianSignatureReverts() public {
        bytes[] memory none = _keys();
        bytes memory sig = _initSig(attackerPk, attacker, k3, none, 0, deadline);
        vm.expectRevert(GuardianRecovery.NotGuardian.selector);
        account.initiateRecoveryBySig(attacker, k3, none, deadline, sig);
        _initiate(g1, k3, none);
        bytes memory sup = _sign(attackerPk, account.supportRecoveryDigest(attacker, 1, deadline));
        vm.expectRevert(GuardianRecovery.NotGuardian.selector);
        account.supportRecoveryBySig(attacker, 1, deadline, sup);
    }

    // ---------- replay ----------

    function test_InitiateSignatureCannotBeReplayedAfterCancel() public {
        bytes[] memory none = _keys();
        bytes memory sig = _initSig(gpk1, g1, k3, none, 0, deadline);
        account.initiateRecoveryBySig(g1, k3, none, deadline, sig);
        _asEntryPoint();
        account.cancelRecovery(1);
        vm.expectRevert(GuardianRecovery.InvalidRecoverySignature.selector);
        account.initiateRecoveryBySig(g1, k3, none, deadline, sig);
        assertEq(account.recoveryCount(), 1);
    }

    function test_SupportSignatureCannotBeReplayedAfterIdAdvanced() public {
        bytes[] memory none = _keys();
        _initiate(g1, k3, none);
        bytes memory sup = _sign(gpk3, account.supportRecoveryDigest(g3, 1, deadline));
        account.supportRecoveryBySig(g3, 1, deadline, sup);
        // same-id replay is blocked by the approval record
        vm.expectRevert(GuardianRecovery.AlreadySupported.selector);
        account.supportRecoveryBySig(g3, 1, deadline, sup);

        _asEntryPoint();
        account.cancelRecovery(1);
        _initiate(g1, k3, none); // id 2
        vm.expectRevert(GuardianRecovery.NoActiveRecovery.selector); // id 1 was cancelled
        account.supportRecoveryBySig(g3, 1, deadline, sup);
        // a signature for id 1 can never approve id 2 (digest binds the id)
        vm.expectRevert(GuardianRecovery.InvalidRecoverySignature.selector);
        account.supportRecoveryBySig(g3, 2, deadline, sup);
        assertFalse(account.hasSupported(2, g3));
    }

    function test_SignatureCannotBeReplayedOnAnotherAccount() public {
        BillfoldAccount other = factory.createAccount(qx1, qy1, bytes32(uint256(2)));
        assertTrue(address(other) != address(account));
        _setGuardiansOn(other, _arr(g1, address(cg), g3), 2, D2, D2);
        deadline = block.timestamp + 1 hours;

        bytes[] memory none = _keys();
        bytes memory sig = _initSig(gpk1, g1, k3, none, 0, deadline); // bound to `account`
        vm.expectRevert(GuardianRecovery.InvalidRecoverySignature.selector);
        other.initiateRecoveryBySig(g1, k3, none, deadline, sig);
        account.initiateRecoveryBySig(g1, k3, none, deadline, sig); // valid on the intended account
        assertEq(other.recoveryCount(), 0);

        bytes memory sup = _sign(gpk3, account.supportRecoveryDigest(g3, 1, deadline));
        vm.prank(g1);
        other.initiateRecovery(k3, none);
        vm.expectRevert(GuardianRecovery.InvalidRecoverySignature.selector);
        other.supportRecoveryBySig(g3, 1, deadline, sup);
    }

    // ---------- per-guardian initiation nonce ----------

    function test_InitiationNonce_StartsAtZeroForEveryone() public view {
        assertEq(account.initiationNonce(g1), 0);
        assertEq(account.initiationNonce(address(cg)), 0);
        assertEq(account.initiationNonce(g3), 0);
        assertEq(account.initiationNonce(attacker), 0);
    }

    function test_InitiationNonce_LiveDigestMatchesIndependentComputation() public {
        bytes[] memory rm = _keys(k1);
        uint256 n = account.initiationNonce(g1);
        bytes32 expected = _typed(address(account), _initStructHash(g1, k3, rm, n, deadline));
        assertEq(account.initiateRecoveryDigest(g1, k3, rm, n, deadline), expected);
        account.initiateRecoveryBySig(g1, k3, rm, deadline, _sign(gpk1, expected));
        n = account.initiationNonce(g1);
        assertEq(n, 1);
        expected = _typed(address(account), _initStructHash(g1, k3, rm, n, deadline));
        assertEq(account.initiateRecoveryDigest(g1, k3, rm, n, deadline), expected);
    }

    function test_FrontRun_DirectInitiationsDoNotInvalidateHonestSignature() public {
        bytes[] memory rm = _keys(k1);
        // honest guardian g1 signs a gasless initiation while recoveryCount == 0
        bytes memory sig = _initSig(gpk1, g1, k3, rm, account.initiationNonce(g1), deadline);

        // malicious guardian g3 front-runs with several direct initiations, bumping recoveryCount
        for (uint256 i; i < 3; ++i) {
            _initiate(g3, k3, _keys());
        }
        assertEq(account.recoveryCount(), 3);
        assertEq(account.initiationNonce(g1), 0);

        // relayer submits the honest signature: still valid, takes the next id
        vm.expectEmit(true, true, false, true, address(account));
        emit GuardianRecovery.RecoveryInitiated(4, g1, k3, rm, 0);
        vm.prank(relayer);
        assertEq(account.initiateRecoveryBySig(g1, k3, rm, deadline, sig), 4);

        assertEq(account.recoveryCount(), 4);
        assertEq(account.initiationNonce(g1), 1);
        assertEq(account.initiationNonce(g3), 0);
        assertTrue(account.hasSupported(4, g1));
        assertFalse(account.hasSupported(4, g3));
        assertEq(account.getRecovery(4).newSigner, k3);
        assertEq(account.getRecovery(4).removeSigners.length, 1);
        assertEq(account.getRecovery(4).approvals, 1);
    }

    function testFuzz_FrontRun_AnyNumberOfDirectInitiationsKeepsSigValid(uint8 rawCount) public {
        uint256 count = bound(rawCount, 0, 12);
        bytes[] memory none = _keys();
        bytes memory sig = _initSig(gpk1, g1, k3, none, 0, deadline);
        for (uint256 i; i < count; ++i) {
            _initiate(g3, k3, none);
        }
        vm.prank(relayer);
        assertEq(account.initiateRecoveryBySig(g1, k3, none, deadline, sig), count + 1);
        assertEq(account.initiationNonce(g1), 1);
    }

    function test_Replay_SameSignatureCannotBeSubmittedTwice() public {
        bytes[] memory none = _keys();
        bytes memory sig = _initSig(gpk1, g1, k3, none, 0, deadline);
        account.initiateRecoveryBySig(g1, k3, none, deadline, sig);
        assertEq(account.initiationNonce(g1), 1);
        vm.expectRevert(GuardianRecovery.InvalidRecoverySignature.selector);
        account.initiateRecoveryBySig(g1, k3, none, deadline, sig);
        assertEq(account.recoveryCount(), 1);
        assertEq(account.initiationNonce(g1), 1);
    }

    function test_Replay_ErcRecoveryOf1271GuardianCannotBeReplayed() public {
        bytes[] memory none = _keys();
        bytes memory sig = _initSig(cgOwnerPk, address(cg), k3, none, 0, deadline);
        account.initiateRecoveryBySig(address(cg), k3, none, deadline, sig);
        vm.expectRevert(GuardianRecovery.InvalidRecoverySignature.selector);
        account.initiateRecoveryBySig(address(cg), k3, none, deadline, sig);
        assertEq(account.initiationNonce(address(cg)), 1);
    }

    function test_StaleAndFutureNonceSignaturesRevert() public {
        bytes[] memory none = _keys();
        bytes memory future = _initSig(gpk1, g1, k3, none, 1, deadline);
        vm.expectRevert(GuardianRecovery.InvalidRecoverySignature.selector);
        account.initiateRecoveryBySig(g1, k3, none, deadline, future); // nonce 1 not yet current

        bytes memory current = _initSig(gpk1, g1, k3, none, 0, deadline);
        account.initiateRecoveryBySig(g1, k3, none, deadline, current); // nonce -> 1
        vm.expectRevert(GuardianRecovery.InvalidRecoverySignature.selector);
        account.initiateRecoveryBySig(g1, k3, none, deadline, current); // stale (0)

        // the previously-future signature is now exactly current
        account.initiateRecoveryBySig(g1, k3, none, deadline, future);
        assertEq(account.initiationNonce(g1), 2);
        assertEq(account.recoveryCount(), 2);
        vm.expectRevert(GuardianRecovery.InvalidRecoverySignature.selector);
        account.initiateRecoveryBySig(g1, k3, none, deadline, future);
    }

    function testFuzz_WrongNonceReverts(uint256 nonce) public {
        vm.assume(nonce != 0);
        bytes[] memory none = _keys();
        bytes memory sig = _initSig(gpk1, g1, k3, none, nonce, deadline);
        vm.expectRevert(GuardianRecovery.InvalidRecoverySignature.selector);
        account.initiateRecoveryBySig(g1, k3, none, deadline, sig);
        assertEq(account.initiationNonce(g1), 0);
        assertEq(account.recoveryCount(), 0);
    }

    function test_Nonces_ArePerGuardian() public {
        bytes[] memory none = _keys();
        account.initiateRecoveryBySig(g1, k3, none, deadline, _initSig(gpk1, g1, k3, none, 0, deadline));
        assertEq(account.initiationNonce(g1), 1);
        assertEq(account.initiationNonce(g3), 0);
        assertEq(account.initiationNonce(address(cg)), 0);

        // g3's nonce is still 0 even though recoveryCount is already 1
        bytes memory sig3 = _initSig(gpk3, g3, k2, none, 0, deadline);
        assertEq(account.initiateRecoveryBySig(g3, k2, none, deadline, sig3), 2);
        assertEq(account.initiationNonce(g3), 1);
        assertEq(account.initiationNonce(g1), 1);

        // g1's next signature must use g1's own nonce (1), not g3's or recoveryCount + 1
        bytes memory wrong = _initSig(gpk1, g1, k3, none, 0, deadline);
        vm.expectRevert(GuardianRecovery.InvalidRecoverySignature.selector);
        account.initiateRecoveryBySig(g1, k3, none, deadline, wrong);
        bytes memory right = _initSig(gpk1, g1, k3, none, 1, deadline);
        assertEq(account.initiateRecoveryBySig(g1, k3, none, deadline, right), 3);
        assertEq(account.initiationNonce(g1), 2);
        assertEq(account.initiationNonce(g3), 1);
    }

    function test_DirectInitiateDoesNotConsumeNonce() public {
        bytes[] memory none = _keys();
        bytes memory sig = _initSig(gpk1, g1, k3, none, 0, deadline);
        _initiate(g1, k2, none);
        _initiate(g1, k3, none);
        assertEq(account.initiationNonce(g1), 0);
        assertEq(account.recoveryCount(), 2);
        assertEq(account.initiateRecoveryBySig(g1, k3, none, deadline, sig), 3);
        assertEq(account.initiationNonce(g1), 1);
    }

    function test_FailedInitiationDoesNotConsumeNonce() public {
        bytes[] memory none = _keys();
        // valid signature but the request itself is invalid (newSigner already a signer) -> whole tx reverts
        bytes memory sig = _initSig(gpk1, g1, k1, none, 0, deadline);
        vm.expectRevert(GuardianRecovery.InvalidRecoveryRequest.selector);
        account.initiateRecoveryBySig(g1, k1, none, deadline, sig);
        assertEq(account.initiationNonce(g1), 0);
        // invalid signature does not consume it either
        bytes memory bad = _initSig(gpk3, g1, k3, none, 0, deadline);
        vm.expectRevert(GuardianRecovery.InvalidRecoverySignature.selector);
        account.initiateRecoveryBySig(g1, k3, none, deadline, bad);
        assertEq(account.initiationNonce(g1), 0);
    }

    function test_SignatureForAnotherAccountReverts_AndNonceUntouched() public {
        BillfoldAccount other = factory.createAccount(qx1, qy1, bytes32(uint256(2)));
        _setGuardiansOn(other, _arr(g1, address(cg), g3), 2, D2, D2);
        deadline = block.timestamp + 1 hours;
        bytes[] memory none = _keys();
        // sign against `other`'s digest and submit to `account`
        bytes memory sigOther = _sign(gpk1, other.initiateRecoveryDigest(g1, k3, none, 0, deadline));
        vm.expectRevert(GuardianRecovery.InvalidRecoverySignature.selector);
        account.initiateRecoveryBySig(g1, k3, none, deadline, sigOther);
        assertEq(account.initiationNonce(g1), 0);
        assertEq(other.initiationNonce(g1), 0);
        // and works on `other`; nonces are per account
        other.initiateRecoveryBySig(g1, k3, none, deadline, sigOther);
        assertEq(other.initiationNonce(g1), 1);
        assertEq(account.initiationNonce(g1), 0);
    }

    function test_TamperedFieldsRevertAndSignatureStaysUsable() public {
        bytes[] memory rm = _keys(k1);
        bytes memory sig = _initSig(gpk1, g1, k3, rm, 0, deadline);
        vm.expectRevert(GuardianRecovery.InvalidRecoverySignature.selector);
        account.initiateRecoveryBySig(g1, k2, rm, deadline, sig);
        vm.expectRevert(GuardianRecovery.InvalidRecoverySignature.selector);
        account.initiateRecoveryBySig(g1, k3, _keys(k2), deadline, sig);
        vm.expectRevert(GuardianRecovery.InvalidRecoverySignature.selector);
        account.initiateRecoveryBySig(g1, k3, rm, deadline - 1, sig);
        vm.expectRevert(GuardianRecovery.InvalidRecoverySignature.selector);
        account.initiateRecoveryBySig(address(cg), k3, rm, deadline, sig);
        assertEq(account.initiationNonce(g1), 0);
        assertEq(account.recoveryCount(), 0);
        assertEq(account.initiateRecoveryBySig(g1, k3, rm, deadline, sig), 1);
    }

    function test_SignatureInvalidOnDifferentChain() public {
        bytes[] memory none = _keys();
        bytes memory sig = _initSig(gpk1, g1, k3, none, 0, deadline);
        vm.chainId(block.chainid + 1);
        vm.expectRevert(GuardianRecovery.InvalidRecoverySignature.selector);
        account.initiateRecoveryBySig(g1, k3, none, deadline, sig);
    }
}
