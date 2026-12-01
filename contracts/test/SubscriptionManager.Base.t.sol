// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {SubscriptionManager} from "../SubscriptionManager.sol";
import {MockERC20, ReentrantToken, FalseToken} from "./Mocks.sol";

abstract contract SubscriptionManagerTestBase is Test {
    SubscriptionManager internal sm;
    MockERC20 internal usdc;
    MockERC20 internal notAllowed;
    ReentrantToken internal evil;
    FalseToken internal falseTok;

    address internal owner = makeAddr("owner");
    address internal merchant = makeAddr("merchant");
    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal carol = makeAddr("carol");

    uint96 internal constant AMOUNT = 10e6;
    uint32 internal constant INTERVAL = 30 days;
    uint256 internal constant START = 1_700_000_000;

    uint256 internal planId;

    function setUp() public virtual {
        vm.warp(START);
        usdc = new MockERC20("Mock USDC", "mUSDC", 6);
        notAllowed = new MockERC20("Nope", "NOPE", 6);
        evil = new ReentrantToken();
        falseTok = new FalseToken();

        address[] memory toks = new address[](3);
        toks[0] = address(usdc);
        toks[1] = address(evil);
        toks[2] = address(falseTok);
        sm = new SubscriptionManager(owner, toks);

        vm.prank(merchant);
        planId = sm.createPlan(address(usdc), AMOUNT, INTERVAL);

        address[3] memory users = [alice, bob, carol];
        for (uint256 i; i < users.length; ++i) {
            usdc.mint(users[i], 1_000e6);
            evil.mint(users[i], 1_000e6);
            vm.prank(users[i]);
            usdc.approve(address(sm), type(uint256).max);
            vm.prank(users[i]);
            evil.approve(address(sm), type(uint256).max);
        }
    }

    function _subscribe(address who, uint256 pid) internal returns (uint256 subId) {
        vm.prank(who);
        subId = sm.subscribe(pid);
    }

    function _plan(address token, uint96 amount, uint32 interval) internal returns (uint256 pid) {
        vm.prank(merchant);
        pid = sm.createPlan(token, amount, interval);
    }

    function _nextChargeAt(uint256 subId) internal view returns (uint64) {
        return sm.getSubscription(subId).nextChargeAt;
    }
}
