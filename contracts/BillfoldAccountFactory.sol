// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {BillfoldAccount} from "./BillfoldAccount.sol";
import {IEntryPoint} from "@openzeppelin/contracts/interfaces/draft-IERC4337.sol";
import {ERC7913WebAuthnVerifier} from "@openzeppelin/contracts/utils/cryptography/verifiers/ERC7913WebAuthnVerifier.sol";
import {Create2} from "@openzeppelin/contracts/utils/Create2.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/// @title Deterministic Billfold passkey account factory
/// @notice Permissionless, idempotent account creation with one shared immutable OZ WebAuthn verifier.
contract BillfoldAccountFactory is ReentrancyGuard {
    IEntryPoint private immutable _entryPoint;
    /// @notice The sole verifier deployed by this factory, shared by all its initial passkey signers.
    address public immutable webAuthnVerifier;
    error InvalidEntryPoint();

    /// @notice Emitted only when a new account is actually deployed, not when returning an existing account.
    event AccountCreated(address indexed account, bytes32 qx, bytes32 qy, bytes32 salt);

    /// @notice Fixes the EntryPoint for every account and deploys exactly one OZ WebAuthn verifier.
    constructor(IEntryPoint entryPoint_) {
        if (address(entryPoint_) == address(0)) revert InvalidEntryPoint();
        _entryPoint = entryPoint_;
        webAuthnVerifier = address(new ERC7913WebAuthnVerifier());
    }

    /// @notice Deploys the deterministic single-passkey account or returns it if already deployed.
    /// @dev Anyone may submit deployment; ownership depends only on the supplied passkey, never msg.sender.
    function createAccount(bytes32 qx, bytes32 qy, bytes32 salt) external nonReentrant returns (BillfoldAccount) {
        bytes memory code = _creationCode(qx, qy);
        address account = Create2.computeAddress(salt, keccak256(code));
        if (account.code.length != 0) return BillfoldAccount(payable(account));
        account = Create2.deploy(0, salt, code);
        emit AccountCreated(account, qx, qy, salt);
        return BillfoldAccount(payable(account));
    }

    /// @notice Returns the counterfactual address using exactly the same init code and salt as creation.
    function getAddress(bytes32 qx, bytes32 qy, bytes32 salt) external view returns (address) {
        return Create2.computeAddress(salt, keccak256(_creationCode(qx, qy)));
    }

    /// @notice Encodes the ERC-7913 key as verifier address followed by the P-256 public key coordinates.
    function signerKey(bytes32 qx, bytes32 qy) public view returns (bytes memory) {
        return abi.encodePacked(webAuthnVerifier, qx, qy);
    }

    function _creationCode(bytes32 qx, bytes32 qy) private view returns (bytes memory) {
        bytes[] memory signers = new bytes[](1);
        signers[0] = signerKey(qx, qy);
        return abi.encodePacked(type(BillfoldAccount).creationCode, abi.encode(_entryPoint, signers, uint64(1)));
    }
}
