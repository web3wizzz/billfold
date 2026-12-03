// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ECDSA} from "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";

/// @dev Minimal ERC-1271 smart-account guardian: a signature is valid iff `signerOwner` signed the hash.
contract MockERC1271Guardian {
    bytes4 internal constant MAGIC = 0x1626ba7e;

    address public immutable signerOwner;

    constructor(address signerOwner_) {
        signerOwner = signerOwner_;
    }

    function isValidSignature(bytes32 hash, bytes calldata signature) external view returns (bytes4) {
        (address recovered, ECDSA.RecoverError err,) = ECDSA.tryRecover(hash, signature);
        if (err == ECDSA.RecoverError.NoError && recovered == signerOwner) return MAGIC;
        return 0xffffffff;
    }

    /// @dev Lets the contract guardian act as msg.sender for direct (non-signature) guardian calls.
    function forward(address target, bytes calldata data) external returns (bytes memory) {
        (bool ok, bytes memory ret) = target.call(data);
        if (!ok) {
            assembly {
                revert(add(ret, 0x20), mload(ret))
            }
        }
        return ret;
    }
}
