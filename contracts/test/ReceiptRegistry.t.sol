// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {IERC20Errors} from "@openzeppelin/contracts/interfaces/draft-IERC6093.sol";
import {ReceiptRegistry} from "../ReceiptRegistry.sol";
import {SubscriptionManager} from "../SubscriptionManager.sol";
import {MockERC20} from "./Mocks.sol";

contract ReceiptRegistryTest is Test {
    ReceiptRegistry internal reg;
    SubscriptionManager internal sm;
    MockERC20 internal usdc;
    MockERC20 internal other; // NOT allowlisted
    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal merchant = makeAddr("merchant");
    address internal manager; // = address(sm), the real manager owning `reg`
    bytes32 internal constant REF = keccak256("invoice-1");

    function setUp() public {
        usdc = new MockERC20("Mock USDC", "mUSDC", 6);
        other = new MockERC20("Other", "OTH", 6);
        address[] memory toks = new address[](1);
        toks[0] = address(usdc);
        sm = new SubscriptionManager(makeAddr("owner"), toks);
        reg = sm.receipts();
        manager = address(sm);
        usdc.mint(alice, 1_000e6);
        usdc.mint(bob, 1_000e6);
        vm.prank(alice);
        usdc.approve(address(reg), type(uint256).max);
        vm.prank(bob);
        usdc.approve(address(reg), type(uint256).max);
    }

    function test_PayMovesFundsPayerToMerchantAndEmitsReceipt() public {
        vm.expectEmit(true, true, true, true, address(reg));
        emit ReceiptRegistry.Receipt(1, alice, merchant, address(usdc), 25e6, REF, 0);
        vm.prank(alice);
        uint256 id = reg.pay(address(usdc), merchant, 25e6, REF);

        assertEq(id, 1);
        assertEq(reg.receiptCount(), 1);
        assertEq(usdc.balanceOf(alice), 975e6);
        assertEq(usdc.balanceOf(merchant), 25e6);
        assertEq(usdc.balanceOf(address(reg)), 0); // non-custodial
    }

    function test_ReceiptIdsIncrementAcrossPayers() public {
        vm.prank(alice);
        assertEq(reg.pay(address(usdc), merchant, 1e6, REF), 1);

        vm.expectEmit(true, true, true, true, address(reg));
        emit ReceiptRegistry.Receipt(2, bob, merchant, address(usdc), 2e6, bytes32(0), 0);
        vm.prank(bob);
        assertEq(reg.pay(address(usdc), merchant, 2e6, bytes32(0)), 2);

        vm.prank(alice);
        assertEq(reg.pay(address(usdc), bob, 3e6, REF), 3);
        assertEq(reg.receiptCount(), 3);
    }

    function test_ZeroMerchantReverts() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(ReceiptRegistry.InvalidMerchant.selector, address(0)));
        reg.pay(address(usdc), address(0), 1e6, REF);
    }

    function test_RegistryAsMerchantReverts() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(ReceiptRegistry.InvalidMerchant.selector, address(reg)));
        reg.pay(address(usdc), address(reg), 1e6, REF);
    }

    function test_ZeroAmountReverts() public {
        vm.prank(alice);
        vm.expectRevert(ReceiptRegistry.InvalidAmount.selector);
        reg.pay(address(usdc), merchant, 0, REF);
    }

    function test_InsufficientAllowanceRevertsAndDoesNotBurnId() public {
        address carol = makeAddr("carol");
        usdc.mint(carol, 10e6);
        vm.prank(carol);
        vm.expectRevert(
            abi.encodeWithSelector(IERC20Errors.ERC20InsufficientAllowance.selector, address(reg), 0, 1e6)
        );
        reg.pay(address(usdc), merchant, 1e6, REF);
        assertEq(reg.receiptCount(), 0);
    }

    function test_InsufficientBalanceReverts() public {
        vm.prank(alice);
        vm.expectRevert(
            abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, alice, 1_000e6, 2_000e6)
        );
        reg.pay(address(usdc), merchant, 2_000e6, REF);
        assertEq(reg.receiptCount(), 0);
    }

    // ---------- manager / subscription-charge recording ----------

    function test_ConstructorStoresManager() public view {
        assertEq(reg.subscriptionManager(), manager);
    }

    function test_ConstructorRejectsZeroManager() public {
        vm.expectRevert(ReceiptRegistry.InvalidSubscriptionManager.selector);
        new ReceiptRegistry(address(0));
    }

    function test_ManagerRecordsChargeWithKind1WithoutMovingFunds() public {
        bytes32 ref = bytes32(uint256(7));
        vm.expectEmit(true, true, true, true, address(reg));
        emit ReceiptRegistry.Receipt(1, alice, merchant, address(usdc), 5e6, ref, 1);
        vm.prank(manager);
        uint256 id = reg.recordSubscriptionCharge(alice, merchant, address(usdc), 5e6, ref);

        assertEq(id, 1);
        assertEq(reg.receiptCount(), 1);
        assertEq(usdc.balanceOf(alice), 1_000e6);
        assertEq(usdc.balanceOf(merchant), 0);
    }

    function test_RecordSubscriptionChargeRevertsForNonManager() public {
        address[4] memory callers = [alice, merchant, address(this), address(reg)];
        for (uint256 i; i < callers.length; ++i) {
            vm.prank(callers[i]);
            vm.expectRevert(ReceiptRegistry.NotSubscriptionManager.selector);
            reg.recordSubscriptionCharge(alice, merchant, address(usdc), 1e6, REF);
        }
        assertEq(reg.receiptCount(), 0);
    }

    function testFuzz_RecordSubscriptionChargeRevertsForAnyOtherCaller(address caller) public {
        vm.assume(caller != manager);
        vm.prank(caller);
        vm.expectRevert(ReceiptRegistry.NotSubscriptionManager.selector);
        reg.recordSubscriptionCharge(alice, merchant, address(usdc), 1e6, REF);
    }

    function test_IdsSharedAcrossPayAndRecordedCharges() public {
        vm.prank(alice);
        assertEq(reg.pay(address(usdc), merchant, 1e6, REF), 1);
        vm.prank(manager);
        assertEq(reg.recordSubscriptionCharge(bob, merchant, address(usdc), 2e6, REF), 2);

        vm.expectEmit(true, true, true, true, address(reg));
        emit ReceiptRegistry.Receipt(3, bob, merchant, address(usdc), 3e6, REF, 0);
        vm.prank(bob);
        assertEq(reg.pay(address(usdc), merchant, 3e6, REF), 3);
        assertEq(reg.receiptCount(), 3);
    }

    // ---------- token allowlist (ITokenPolicy) ----------

    function test_RegistryIsBuiltByManagerAndAllowsOnlyAllowlistedToken() public view {
        assertEq(reg.subscriptionManager(), address(sm));
        assertTrue(sm.isTokenAllowed(address(usdc)));
        assertFalse(sm.isTokenAllowed(address(other)));
    }

    function test_PayNonAllowlistedTokenRevertsConsumesNoIdAndMovesNoFunds() public {
        other.mint(alice, 100e6);
        vm.prank(alice);
        other.approve(address(reg), type(uint256).max);

        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(ReceiptRegistry.TokenNotAllowed.selector, address(other)));
        reg.pay(address(other), merchant, 10e6, REF);

        assertEq(reg.receiptCount(), 0);
        assertEq(other.balanceOf(alice), 100e6);
        assertEq(other.balanceOf(merchant), 0);
        assertEq(other.balanceOf(address(reg)), 0);

        // next successful payment still gets id 1 (no id burned)
        vm.prank(alice);
        assertEq(reg.pay(address(usdc), merchant, 1e6, REF), 1);
    }

    function test_PayNonAllowlistedEoaTokenRevertsTokenNotAllowed() public {
        address eoa = makeAddr("notAToken");
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(ReceiptRegistry.TokenNotAllowed.selector, eoa));
        reg.pay(eoa, merchant, 1e6, REF);
        assertEq(reg.receiptCount(), 0);
    }

    function test_PayZeroAddressTokenRevertsTokenNotAllowed() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(ReceiptRegistry.TokenNotAllowed.selector, address(0)));
        reg.pay(address(0), merchant, 1e6, REF);
    }

    function test_MerchantAndAmountValidationPrecedeTokenCheck() public {
        vm.startPrank(alice);
        vm.expectRevert(abi.encodeWithSelector(ReceiptRegistry.InvalidMerchant.selector, address(0)));
        reg.pay(address(other), address(0), 1e6, REF);
        vm.expectRevert(ReceiptRegistry.InvalidAmount.selector);
        reg.pay(address(other), merchant, 0, REF);
        vm.stopPrank();
    }

    function test_PayAllowlistedTokenSucceeds() public {
        vm.prank(alice);
        assertEq(reg.pay(address(usdc), merchant, 10e6, REF), 1);
        assertEq(usdc.balanceOf(merchant), 10e6);
    }

    function testFuzz_PayRevertsForAnyNonAllowlistedToken(address token) public {
        vm.assume(token != address(usdc));
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(ReceiptRegistry.TokenNotAllowed.selector, token));
        reg.pay(token, merchant, 1e6, REF);
        assertEq(reg.receiptCount(), 0);
    }

    function testFuzz_PayConservesFunds(uint256 amount, address to, bytes32 ref) public {
        vm.assume(to != address(0) && to != address(reg) && to != alice);
        amount = bound(amount, 1, 1_000e6);
        uint256 toBefore = usdc.balanceOf(to);
        vm.prank(alice);
        uint256 id = reg.pay(address(usdc), to, amount, ref);
        assertEq(id, 1);
        assertEq(usdc.balanceOf(alice), 1_000e6 - amount);
        assertEq(usdc.balanceOf(to), toBefore + amount);
    }
}
