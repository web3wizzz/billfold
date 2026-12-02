// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Account} from "@openzeppelin/contracts/account/Account.sol";
import {IEntryPoint} from "@openzeppelin/contracts/interfaces/draft-IERC4337.sol";
import {MultiSignerERC7913} from "@openzeppelin/contracts/utils/cryptography/signers/MultiSignerERC7913.sol";
import {GuardianRecovery} from "./GuardianRecovery.sol";
import {Address} from "@openzeppelin/contracts/utils/Address.sol";

/// @title Billfold passkey smart account
/// @notice Uses OZ ERC-7913 multisignatures without custom cryptography or privileged administrators.
/// @dev Signatures are abi.encode(bytes[] signers, bytes[] signatures), over the EntryPoint userOpHash.
/// The inherited receive function accepts native Arc gas currency. Native units are distinct from ERC-20 base units.
contract BillfoldAccount is Account, MultiSignerERC7913, GuardianRecovery {
    /// @notice One atomic execution step; value is denominated in native EVM base units.
    struct Call {
        address target;
        uint256 value;
        bytes data;
    }

    IEntryPoint private immutable _entryPoint;
    error InvalidEntryPoint();

    /// @notice Initializes the permanent EntryPoint and the initial authorized ERC-7913 signer set.
    /// @dev OZ's base constructor calls _addSigners and _setThreshold and rejects unreachable or zero thresholds.
    constructor(IEntryPoint entryPoint_, bytes[] memory initialSigners, uint64 initialThreshold)
        MultiSignerERC7913(initialSigners, initialThreshold)
    {
        if (address(entryPoint_) == address(0)) revert InvalidEntryPoint();
        _entryPoint = entryPoint_;
    }

    /// @notice Returns the constructor-selected EntryPoint, never OZ's default v0.9 address.
    function entryPoint() public view override returns (IEntryPoint) { return _entryPoint; }

    /// @notice Executes a call authorized by the EntryPoint or the account itself, bubbling revert data.
    /// @dev Reentrant execution is blocked; executing a self-call to signer management remains supported.
    function execute(address target, uint256 value, bytes calldata data)
        external onlyEntryPointOrSelf nonReentrant returns (bytes memory)
    {
        return _execute(target, value, data);
    }

    /// @notice Executes all calls atomically; one failure rolls back the entire batch.
    function executeBatch(Call[] calldata calls) external onlyEntryPointOrSelf nonReentrant {
        for (uint256 i; i < calls.length; ++i) {
            _execute(calls[i].target, calls[i].value, calls[i].data);
        }
    }

    /// @notice Adds authorized ERC-7913 keys through the EntryPoint or an authorized account self-call.
    function addSigners(bytes[] calldata signers) external onlyEntryPointOrSelf { _addSigners(signers); }

    /// @notice Removes keys only if the current threshold remains reachable.
    function removeSigners(bytes[] calldata signers) external onlyEntryPointOrSelf { _removeSigners(signers); }

    /// @notice Sets a nonzero signature threshold not exceeding the signer count.
    function setThreshold(uint64 newThreshold) external onlyEntryPointOrSelf { _setThreshold(newThreshold); }

    /// @dev Guardian management uses the same EntryPoint-or-self authorization as signer management.
    function _checkSigner() internal view override { _checkEntryPointOrSelf(); }

    function _execute(address target, uint256 value, bytes calldata data) private returns (bytes memory) {
        // Unlike functionCallWithValue, this permits native transfers to EOAs and precompile calls.
        (bool success, bytes memory result) = target.call{value: value}(data);
        return Address.verifyCallResult(success, result);
    }
}
