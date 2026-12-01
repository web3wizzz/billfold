// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {SubscriptionManager} from "../SubscriptionManager.sol";
import {SubscriptionManagerTestBase} from "./SubscriptionManager.Base.t.sol";

contract SubscriptionHandler is Test {
    SubscriptionManager public sm;
    address[3] public users;
    uint256 public planId;
    uint96 public amount;
    uint256 public ghostCharges;
    uint256[] public subIds;

    constructor(SubscriptionManager sm_, address[3] memory users_, uint256 planId_, uint96 amount_) {
        sm = sm_;
        users = users_;
        planId = planId_;
        amount = amount_;
    }

    function subscribe(uint256 u) external {
        address user = users[u % 3];
        if (sm.subscriptionOf(user, planId) != 0) return;
        vm.prank(user);
        subIds.push(sm.subscribe(planId));
    }

    function charge(uint256 i) external {
        if (subIds.length == 0) return;
        try sm.charge(subIds[i % subIds.length]) returns (bool ok) {
            if (ok) ++ghostCharges;
        } catch {}
    }

    function cancel(uint256 i) external {
        if (subIds.length == 0) return;
        uint256 id = subIds[i % subIds.length];
        SubscriptionManager.Subscription memory s = sm.getSubscription(id);
        if (!s.active) return;
        vm.prank(s.subscriber);
        sm.cancel(id);
    }

    function warp(uint256 secs) external {
        skip(bound(secs, 0, 40 days));
    }
}

contract SubscriptionManagerInvariantTest is SubscriptionManagerTestBase {
    SubscriptionHandler internal handler;
    uint256 internal total;

    function setUp() public override {
        super.setUp();
        handler = new SubscriptionHandler(sm, [alice, bob, carol], planId, AMOUNT);
        total = usdc.balanceOf(alice) + usdc.balanceOf(bob) + usdc.balanceOf(carol) + usdc.balanceOf(merchant);
        targetContract(address(handler));
    }

    /// The manager is non-custodial: it never holds tokens.
    function invariant_ManagerHoldsNoFunds() public view {
        assertEq(usdc.balanceOf(address(sm)), 0);
    }

    /// Funds are conserved and the merchant received exactly amount * successful charges.
    function invariant_FundsConservedAndMerchantPaidExactly() public view {
        uint256 sum =
            usdc.balanceOf(alice) + usdc.balanceOf(bob) + usdc.balanceOf(carol) + usdc.balanceOf(merchant);
        assertEq(sum, total);
        assertEq(usdc.balanceOf(merchant), handler.ghostCharges() * uint256(AMOUNT));
    }
}
