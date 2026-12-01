// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/// @notice Minimal view of the manager's permanent token allowlist.
interface ITokenPolicy {
    /// @notice Returns whether a token is on the fixed allowlist.
    function isTokenAllowed(address token) external view returns (bool);
}

/// @title Billfold payment receipt router
/// @notice Routes tokens directly to merchants without custody, owners, or administrators.
/// @dev Successful subscription charges emit both SubscriptionManager.Charged and Receipt.
/// Receipts record the requested ERC-20 amount; use standard, non-fee-on-transfer tokens for exact merchant credits.
contract ReceiptRegistry is ReentrancyGuard {
    using SafeERC20 for IERC20;
    address public immutable subscriptionManager;
    uint256 private _receiptCount;
    error InvalidMerchant(address merchant);
    error InvalidAmount();
    error InvalidSubscriptionManager();
    error NotSubscriptionManager();
    error TokenNotAllowed(address token);

    /// @notice Records a successful payment; kind 0 is a direct payment and kind 1 is a subscription charge.
    event Receipt(uint256 indexed receiptId, address indexed payer, address indexed merchant, address token, uint256 amount, bytes32 ref, uint8 kind);

    /// @notice Sets the only manager authorized to record subscription charges.
    constructor(address subscriptionManager_) {
        if (subscriptionManager_ == address(0)) revert InvalidSubscriptionManager();
        subscriptionManager = subscriptionManager_;
    }

    /// @notice Pulls approved ERC-20 funds directly from the caller to a merchant and emits a receipt.
    /// @dev Only tokens on the subscription manager's permanent allowlist are accepted (USDC-only MVP).
    /// Amount uses token base units (6 decimals for Arc USDC). Native gas balances are not ERC-20 approvals.
    function pay(address token, address merchant, uint256 amount, bytes32 ref)
        external nonReentrant returns (uint256 receiptId)
    {
        if (merchant == address(0) || merchant == address(this)) revert InvalidMerchant(merchant);
        if (amount == 0) revert InvalidAmount();
        if (!ITokenPolicy(subscriptionManager).isTokenAllowed(token)) revert TokenNotAllowed(token);
        receiptId = ++_receiptCount;
        IERC20(token).safeTransferFrom(msg.sender, merchant, amount);
        emit Receipt(receiptId, msg.sender, merchant, token, amount, ref, 0);
    }

    /// @notice Records a successful subscription charge without moving funds; only the subscription manager may call.
    function recordSubscriptionCharge(address payer, address merchant, address token, uint256 amount, bytes32 ref)
        external returns (uint256 receiptId)
    {
        if (msg.sender != subscriptionManager) revert NotSubscriptionManager();
        receiptId = ++_receiptCount;
        emit Receipt(receiptId, payer, merchant, token, amount, ref, 1);
    }

    /// @notice Returns the number of successful direct payments and subscription charges; receipt IDs start at one.
    function receiptCount() external view returns (uint256) { return _receiptCount; }
}
