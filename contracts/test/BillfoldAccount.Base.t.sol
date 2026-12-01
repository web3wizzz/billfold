// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {Base64} from "@openzeppelin/contracts/utils/Base64.sol";
import {IEntryPoint, PackedUserOperation} from "@openzeppelin/contracts/interfaces/draft-IERC4337.sol";
import {BillfoldAccount} from "../BillfoldAccount.sol";
import {BillfoldAccountFactory} from "../BillfoldAccountFactory.sol";
import {SubscriptionManager} from "../SubscriptionManager.sol";
import {MockERC20} from "./Mocks.sol";

abstract contract BillfoldAccountTestBase is Test {
    address internal constant ENTRY_POINT = 0x0000000071727De22E5E9d8BAf0edAc6f37da032;
    uint256 internal constant P256_N = 0xFFFFFFFF00000000FFFFFFFFFFFFFFFFBCE6FAADA7179E84F3B9CAC2FC632551;
    uint256 internal constant SUCCESS = 0;
    uint256 internal constant FAILED = 1;

    BillfoldAccountFactory internal factory;
    BillfoldAccount internal account;
    MockERC20 internal usdc;
    SubscriptionManager internal sm;

    uint256 internal pk1 = 0xA11CE;
    uint256 internal pk2 = 0xB0B;
    bytes32 internal qx1;
    bytes32 internal qy1;
    bytes32 internal qx2;
    bytes32 internal qy2;
    bytes32 internal constant SALT = bytes32(uint256(1));

    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal merchant = makeAddr("merchant");

    function setUp() public virtual {
        (uint256 x1, uint256 y1) = vm.publicKeyP256(pk1);
        (uint256 x2, uint256 y2) = vm.publicKeyP256(pk2);
        (qx1, qy1, qx2, qy2) = (bytes32(x1), bytes32(y1), bytes32(x2), bytes32(y2));

        factory = new BillfoldAccountFactory(IEntryPoint(ENTRY_POINT));
        account = factory.createAccount(qx1, qy1, SALT);

        usdc = new MockERC20("Mock USDC", "mUSDC", 6);
        address[] memory toks = new address[](1);
        toks[0] = address(usdc);
        sm = new SubscriptionManager(makeAddr("owner"), toks);
    }

    function _key1() internal view returns (bytes memory) {
        return factory.signerKey(qx1, qy1);
    }

    function _key2() internal view returns (bytes memory) {
        return factory.signerKey(qx2, qy2);
    }

    /// @dev Builds the WebAuthn assertion for `challengeHash` signed by `pk`.
    function _webauthn(uint256 pk, bytes32 challengeHash, bytes1 flags) internal view returns (bytes memory) {
        bytes memory authData = abi.encodePacked(keccak256("billfold.app"), flags, uint32(1));
        string memory clientDataJSON = string.concat(
            '{"type":"webauthn.get","challenge":"',
            Base64.encodeURL(abi.encodePacked(challengeHash)),
            '","origin":"https://billfold.app"}'
        );
        bytes32 digest = sha256(abi.encodePacked(authData, sha256(bytes(clientDataJSON))));
        (bytes32 r, bytes32 s) = vm.signP256(pk, digest);
        if (uint256(s) > P256_N / 2) s = bytes32(P256_N - uint256(s)); // low-s
        // "type" starts at index 1, "challenge" at index 23 (1 + 21 + 1)
        return abi.encode(r, s, uint256(23), uint256(1), authData, clientDataJSON);
    }

    function _wrap(bytes memory signerKey_, bytes memory sig) internal pure returns (bytes memory) {
        bytes[] memory signers = new bytes[](1);
        bytes[] memory sigs = new bytes[](1);
        signers[0] = signerKey_;
        sigs[0] = sig;
        return abi.encode(signers, sigs);
    }

    function _userOp(address sender, bytes memory signature) internal pure returns (PackedUserOperation memory op) {
        op.sender = sender;
        op.signature = signature;
    }

    function _validate(BillfoldAccount acct, bytes32 opHash, bytes memory signature) internal returns (uint256) {
        PackedUserOperation memory op = _userOp(address(acct), signature);
        vm.prank(ENTRY_POINT);
        return acct.validateUserOp(op, opHash, 0);
    }

    function _asEntryPoint() internal {
        vm.prank(ENTRY_POINT);
    }
}
