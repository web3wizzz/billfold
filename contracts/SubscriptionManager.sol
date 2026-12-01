// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Ownable2Step} from "@openzeppelin/contracts/access/Ownable2Step.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {ReceiptRegistry} from "./ReceiptRegistry.sol";

/// @dev The ERC-20 selector is unchanged; return data is checked explicitly to avoid ABI-decoding reverts.
interface IBillfoldTokenTransfer {
    /// @notice Requests a token transfer; the caller must inspect the raw ERC-20 boolean return value.
    function transferFrom(address from, address to, uint256 amount) external;
}

/// @title Billfold recurring ERC-20 payments
/// @notice Noncustodial subscriptions. Only vetted, standard, non-fee-on-transfer tokens belong in the fixed allowlist.
contract SubscriptionManager is Ownable2Step, Pausable, ReentrancyGuard {
    /// @notice Immutable payment terms, except for the merchant-controlled paused flag.
    struct Plan {
        address merchant;
        address token;
        uint96 amount;
        uint32 interval;
        bool paused;
    }

    /// @notice Subscriber authorization and the current charging schedule.
    struct Subscription {
        uint256 planId;
        address subscriber;
        uint64 nextChargeAt;
        uint64 lastChargedAt;
        bool active;
    }

    /// @notice Recoverable payment failure categories.
    enum ChargeFailReason { InsufficientBalance, InsufficientAllowance, TransferFailed }
    enum ChargeStatus { Charged, Inactive, PlanPaused, NotDue, Failed }

    /// @notice Minimum permitted period between successful charges.
    uint32 public constant MIN_INTERVAL = 60 seconds;
    /// @notice Maximum permitted period between successful charges.
    uint32 public constant MAX_INTERVAL = 365 days;

    /// @notice Registry emitting receipts for direct payments and successful subscription charges.
    ReceiptRegistry public immutable receipts;

    mapping(address => bool) private _allowedTokens;
    mapping(uint256 => Plan) private _plans;
    mapping(uint256 => Subscription) private _subscriptions;
    mapping(address => mapping(uint256 => uint256)) private _subscriptionOf;
    uint256 private _planCount;
    uint256 private _subscriptionCount;

    error InvalidToken(address token);
    error TokenNotAllowed(address token);
    error InvalidAmount();
    error InvalidInterval(uint32 interval);
    error PlanNotFound(uint256 planId);
    error NotPlanMerchant();
    error AlreadySubscribed(uint256 subId);
    error SubscriptionNotActive();
    error NotSubscriber();
    error PlanIsPaused();
    error NotDueYet(uint64 nextChargeAt);
    error OwnershipRenunciationDisabled();
    error TimestampOutOfRange();

    /// @notice A merchant created immutable payment terms.
    event PlanCreated(uint256 indexed planId, address indexed merchant, address token, uint96 amount, uint32 interval);
    /// @notice A merchant changed a plan's pause flag.
    event PlanPausedSet(uint256 indexed planId, bool paused);
    /// @notice A subscriber authorized a plan; the first charge is immediately due.
    event Subscribed(uint256 indexed subId, uint256 indexed planId, address indexed subscriber, uint64 nextChargeAt);
    /// @notice A subscriber revoked a subscription.
    event Cancelled(uint256 indexed subId, uint256 indexed planId, address indexed subscriber);
    /// @notice A scheduled payment succeeded; both Charged and ReceiptRegistry.Receipt are emitted.
    event Charged(uint256 indexed subId, uint256 indexed planId, address indexed subscriber, address merchant, address token, uint256 amount, uint64 nextChargeAt);
    /// @notice A payment failed without advancing its schedule.
    event ChargeFailed(uint256 indexed subId, uint256 indexed planId, address indexed subscriber, ChargeFailReason reason);

    /// @notice Creates the receipt registry and sets the pauser and permanent token allowlist. Token code alone is not a security review.
    constructor(address owner_, address[] memory allowedTokens_) Ownable(owner_) {
        receipts = new ReceiptRegistry(address(this));
        for (uint256 i; i < allowedTokens_.length; ++i) {
            address token = allowedTokens_[i];
            if (token == address(0) || token.code.length == 0) revert InvalidToken(token);
            _allowedTokens[token] = true;
        }
    }

    /// @notice Pauses new plans, subscriptions, and charges; cancellation remains available.
    function pause() external onlyOwner { _pause(); }

    /// @notice Resumes the protocol.
    function unpause() external onlyOwner { _unpause(); }

    /// @notice Disabled so the protocol cannot lose its pauser permanently.
    function renounceOwnership() public override onlyOwner { revert OwnershipRenunciationDisabled(); }

    /// @notice Creates immutable payment terms owned by the caller.
    function createPlan(address token, uint96 amount, uint32 interval) external whenNotPaused returns (uint256 planId) {
        if (!_allowedTokens[token]) revert TokenNotAllowed(token);
        if (amount == 0) revert InvalidAmount();
        if (interval < MIN_INTERVAL || interval > MAX_INTERVAL) revert InvalidInterval(interval);
        planId = ++_planCount;
        _plans[planId] = Plan(msg.sender, token, amount, interval, false);
        emit PlanCreated(planId, msg.sender, token, amount, interval);
    }

    /// @notice Lets only a plan's merchant change its pause flag, including during a protocol pause.
    function setPlanPaused(uint256 planId, bool paused_) external {
        Plan storage plan = _plans[planId];
        if (plan.merchant == address(0)) revert PlanNotFound(planId);
        if (msg.sender != plan.merchant) revert NotPlanMerchant();
        plan.paused = paused_;
        emit PlanPausedSet(planId, paused_);
    }

    /// @notice Authorizes one active subscription per caller and plan without moving funds.
    function subscribe(uint256 planId) external whenNotPaused returns (uint256 subId) {
        Plan storage plan = _plans[planId];
        if (plan.merchant == address(0)) revert PlanNotFound(planId);
        if (plan.paused) revert PlanIsPaused();
        uint256 existing = _subscriptionOf[msg.sender][planId];
        if (existing != 0) revert AlreadySubscribed(existing);
        if (block.timestamp > type(uint64).max) revert TimestampOutOfRange();
        subId = ++_subscriptionCount;
        uint64 now_ = uint64(block.timestamp);
        _subscriptions[subId] = Subscription(planId, msg.sender, now_, 0, true);
        _subscriptionOf[msg.sender][planId] = subId;
        emit Subscribed(subId, planId, msg.sender, now_);
    }

    /// @notice Revokes the caller's active subscription, even when the protocol or plan is paused.
    function cancel(uint256 subId) external {
        Subscription storage sub = _subscriptions[subId];
        if (!sub.active) revert SubscriptionNotActive();
        if (sub.subscriber != msg.sender) revert NotSubscriber();
        sub.active = false;
        delete _subscriptionOf[msg.sender][sub.planId];
        emit Cancelled(subId, sub.planId, msg.sender);
    }

    /// @notice Attempts exactly one due payment; recoverable token failures return false.
    function charge(uint256 subId) external nonReentrant whenNotPaused returns (bool charged) {
        ChargeStatus status = _charge(subId);
        if (status == ChargeStatus.Inactive) revert SubscriptionNotActive();
        if (status == ChargeStatus.PlanPaused) revert PlanIsPaused();
        if (status == ChargeStatus.NotDue) revert NotDueYet(_subscriptions[subId].nextChargeAt);
        return status == ChargeStatus.Charged;
    }

    /// @notice Attempts each payment independently; inactive, paused, or early entries are silently skipped.
    /// @dev Like every EVM transaction, the batch still requires sufficient gas for all supplied entries.
    function chargeBatch(uint256[] calldata subIds) external nonReentrant whenNotPaused returns (uint256 chargedCount) {
        for (uint256 i; i < subIds.length; ++i) {
            if (_charge(subIds[i]) == ChargeStatus.Charged) ++chargedCount;
        }
    }

    /// @notice Returns a plan; an unknown ID returns an all-zero struct.
    function getPlan(uint256 planId) external view returns (Plan memory) { return _plans[planId]; }

    /// @notice Returns a subscription; an unknown ID returns an all-zero struct.
    function getSubscription(uint256 subId) external view returns (Subscription memory) { return _subscriptions[subId]; }

    /// @notice Whether a subscription is eligible for an attempt, without checking funds or approval.
    function isDue(uint256 subId) external view returns (bool) {
        Subscription storage sub = _subscriptions[subId];
        return sub.active && !paused() && !_plans[sub.planId].paused && block.timestamp >= sub.nextChargeAt;
    }

    /// @notice Returns the active subscription ID, or zero if none exists.
    function subscriptionOf(address subscriber, uint256 planId) external view returns (uint256) {
        return _subscriptionOf[subscriber][planId];
    }

    /// @notice Returns the total number of plans ever created.
    function planCount() external view returns (uint256) { return _planCount; }

    /// @notice Returns the total number of subscriptions ever created, including cancelled ones.
    function subscriptionCount() external view returns (uint256) { return _subscriptionCount; }

    /// @notice Returns whether a token was allowlisted at construction.
    function isTokenAllowed(address token) external view returns (bool) { return _allowedTokens[token]; }

    function _charge(uint256 subId) internal returns (ChargeStatus) {
        Subscription storage sub = _subscriptions[subId];
        if (!sub.active) return ChargeStatus.Inactive;
        Plan storage plan = _plans[sub.planId];
        if (plan.paused) return ChargeStatus.PlanPaused;
        if (block.timestamp < sub.nextChargeAt) return ChargeStatus.NotDue;
        (bool ok, uint256 available) = _readTokenUint(plan.token, abi.encodeCall(IERC20.balanceOf, (sub.subscriber)));
        if (!ok) return _failed(subId, sub, ChargeFailReason.TransferFailed);
        if (available < plan.amount) return _failed(subId, sub, ChargeFailReason.InsufficientBalance);
        (ok, available) = _readTokenUint(plan.token, abi.encodeCall(IERC20.allowance, (sub.subscriber, address(this))));
        if (!ok) return _failed(subId, sub, ChargeFailReason.TransferFailed);
        if (available < plan.amount) return _failed(subId, sub, ChargeFailReason.InsufficientAllowance);
        if (block.timestamp > type(uint64).max - uint256(plan.interval)) {
            return _failed(subId, sub, ChargeFailReason.TransferFailed);
        }
        uint64 previousNext = sub.nextChargeAt;
        uint64 previousLast = sub.lastChargedAt;
        sub.nextChargeAt = uint64(block.timestamp + plan.interval);
        sub.lastChargedAt = uint64(block.timestamp);
        if (!_transfer(plan.token, sub.subscriber, plan.merchant, plan.amount)) {
            sub.nextChargeAt = previousNext;
            sub.lastChargedAt = previousLast;
            return _failed(subId, sub, ChargeFailReason.TransferFailed);
        }
        receipts.recordSubscriptionCharge(sub.subscriber, plan.merchant, plan.token, plan.amount, bytes32(subId));
        emit Charged(subId, sub.planId, sub.subscriber, plan.merchant, plan.token, plan.amount, sub.nextChargeAt);
        return ChargeStatus.Charged;
    }

    function _failed(uint256 subId, Subscription storage sub, ChargeFailReason reason) private returns (ChargeStatus) {
        emit ChargeFailed(subId, sub.planId, sub.subscriber, reason);
        return ChargeStatus.Failed;
    }

    function _readTokenUint(address token, bytes memory data) private view returns (bool ok, uint256 value) {
        // Copy at most one word, so unexpected large return data cannot force an allocation.
        assembly ("memory-safe") {
            let ptr := mload(0x40)
            ok := staticcall(gas(), token, add(data, 0x20), mload(data), ptr, 0x20)
            ok := and(ok, eq(returndatasize(), 0x20))
            value := mload(ptr)
        }
    }

    function _transfer(address token, address from, address to, uint256 amount) private returns (bool) {
        // No ABI return decoding in the try expression: even malformed booleans become recoverable failures.
        try IBillfoldTokenTransfer(token).transferFrom(from, to, amount) {
            uint256 size;
            uint256 result;
            assembly ("memory-safe") {
                size := returndatasize()
                if eq(size, 0x20) {
                    let ptr := mload(0x40)
                    returndatacopy(ptr, 0, 0x20)
                    result := mload(ptr)
                }
            }
            return size == 32 && result == 1;
        } catch {
            return false;
        }
    }
}
