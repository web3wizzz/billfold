// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console} from "forge-std/Script.sol";
import {IEntryPoint} from "@openzeppelin/contracts/interfaces/draft-IERC4337.sol";
import {SubscriptionManager} from "../SubscriptionManager.sol";
import {BillfoldAccountFactory} from "../BillfoldAccountFactory.sol";

/// @notice Deploys Billfold to Arc. ReceiptRegistry is created by SubscriptionManager (read `receipts()`).
/// Usage (testnet):
///   forge script contracts/script/Deploy.s.sol --rpc-url $ARC_TESTNET_RPC_URL --broadcast \
///     --account <keystore-name>
/// Env: PAUSER (address allowed to pause the protocol; defaults to the broadcaster).
contract Deploy is Script {
    /// Arc USDC (ERC-20 view, 6 decimals), identical on Arc mainnet and testnet.
    address internal constant USDC = 0x3600000000000000000000000000000000000000;
    /// ERC-4337 EntryPoint v0.7, deployed on Arc testnet.
    address internal constant ENTRY_POINT_V07 = 0x0000000071727De22E5E9d8BAf0edAc6f37da032;

    function run() external {
        address pauser = vm.envOr("PAUSER", msg.sender);
        address[] memory tokens = new address[](1);
        tokens[0] = USDC;

        vm.startBroadcast();
        SubscriptionManager manager = new SubscriptionManager(pauser, tokens);
        BillfoldAccountFactory factory = new BillfoldAccountFactory(IEntryPoint(ENTRY_POINT_V07));
        vm.stopBroadcast();

        console.log("SubscriptionManager:", address(manager));
        console.log("ReceiptRegistry:    ", address(manager.receipts()));
        console.log("AccountFactory:     ", address(factory));
        console.log("WebAuthn verifier:  ", factory.webAuthnVerifier());
    }
}
