// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Vm} from "forge-std/Vm.sol";
import {SubscriptionManager} from "../SubscriptionManager.sol";
import {ReceiptRegistry} from "../ReceiptRegistry.sol";
import {SubscriptionManagerTestBase} from "./SubscriptionManager.Base.t.sol";

contract SubscriptionManagerReceiptTest is SubscriptionManagerTestBase {
    bytes32 internal constant RECEIPT_SIG =
        keccak256("Receipt(uint256,address,address,address,uint256,bytes32,uint8)");

    ReceiptRegistry internal reg;

    function setUp() public override {
        super.setUp();
        reg = sm.receipts();
    }

    // ---------- helpers ----------

    /// Returns only the Receipt logs emitted by the manager's registry.
    function _receipts(Vm.Log[] memory logs) internal view returns (Vm.Log[] memory out) {
        uint256 n;
        for (uint256 i; i < logs.length; ++i) {
            if (logs[i].emitter == address(reg) && logs[i].topics[0] == RECEIPT_SIG) ++n;
        }
        out = new Vm.Log[](n);
        uint256 j;
        for (uint256 i; i < logs.length; ++i) {
            if (logs[i].emitter == address(reg) && logs[i].topics[0] == RECEIPT_SIG) out[j++] = logs[i];
        }
    }

    function _assertReceipt(
        Vm.Log memory l,
        uint256 id,
        address payer,
        address to,
        address token,
        uint256 amount,
        bytes32 ref,
        uint8 kind
    ) internal pure {
        assertEq(uint256(l.topics[1]), id, "receiptId");
        assertEq(address(uint160(uint256(l.topics[2]))), payer, "payer");
        assertEq(address(uint160(uint256(l.topics[3]))), to, "merchant");
        (address t, uint256 a, bytes32 r, uint8 k) = abi.decode(l.data, (address, uint256, bytes32, uint8));
        assertEq(t, token, "token");
        assertEq(a, amount, "amount");
        assertEq(r, ref, "ref");
        assertEq(uint256(k), uint256(kind), "kind");
    }

    function _drain(address who) internal {
        uint256 amt = usdc.balanceOf(who);
        vm.prank(who);
        usdc.transfer(carol, amt);
    }

    function _pay(address who, uint256 amt) internal returns (uint256) {
        vm.startPrank(who);
        usdc.approve(address(reg), type(uint256).max);
        uint256 id = reg.pay(address(usdc), merchant, amt, bytes32("inv"));
        vm.stopPrank();
        return id;
    }

    // ---------- wiring ----------

    function test_ManagerDeploysOwnRegistryBoundToItself() public view {
        assertTrue(address(reg) != address(0));
        assertGt(address(reg).code.length, 0);
        assertEq(reg.subscriptionManager(), address(sm));
        assertEq(reg.receiptCount(), 0);
    }

    function test_TwoManagersGetDistinctRegistries() public {
        address[] memory toks = new address[](1);
        toks[0] = address(usdc);
        SubscriptionManager sm2 = new SubscriptionManager(owner, toks);
        assertTrue(address(sm2.receipts()) != address(reg));
        assertEq(sm2.receipts().subscriptionManager(), address(sm2));
    }

    function test_ManagerCannotBeImpersonatedOnRegistry() public {
        vm.prank(owner);
        vm.expectRevert(ReceiptRegistry.NotSubscriptionManager.selector);
        reg.recordSubscriptionCharge(alice, merchant, address(usdc), AMOUNT, bytes32(uint256(1)));
        vm.prank(merchant);
        vm.expectRevert(ReceiptRegistry.NotSubscriptionManager.selector);
        reg.recordSubscriptionCharge(alice, merchant, address(usdc), AMOUNT, bytes32(uint256(1)));
        assertEq(reg.receiptCount(), 0);
    }

    // ---------- successful charge ----------

    function test_ChargeEmitsExactlyOneKind1ReceiptWithSubIdRef() public {
        uint256 subId = _subscribe(alice, planId);
        vm.recordLogs();
        assertTrue(sm.charge(subId));
        Vm.Log[] memory r = _receipts(vm.getRecordedLogs());

        assertEq(r.length, 1);
        _assertReceipt(r[0], 1, alice, merchant, address(usdc), AMOUNT, bytes32(subId), 1);
        assertEq(reg.receiptCount(), 1);
    }

    function test_ChargeReceiptMatchesExpectEmit() public {
        uint256 subId = _subscribe(alice, planId);
        vm.expectEmit(true, true, true, true, address(reg));
        emit ReceiptRegistry.Receipt(1, alice, merchant, address(usdc), AMOUNT, bytes32(subId), 1);
        vm.expectEmit(true, true, true, true, address(sm));
        emit SubscriptionManager.Charged(
            subId, planId, alice, merchant, address(usdc), AMOUNT, uint64(block.timestamp + INTERVAL)
        );
        assertTrue(sm.charge(subId));
    }

    function test_ChargeReceiptUsesPlanTokenAndAmountForCustomPlan() public {
        uint256 pid = _plan(address(evil), 3e6, 1 days);
        uint256 subId = _subscribe(bob, pid);
        vm.recordLogs();
        assertTrue(sm.charge(subId));
        Vm.Log[] memory r = _receipts(vm.getRecordedLogs());
        assertEq(r.length, 1);
        _assertReceipt(r[0], 1, bob, merchant, address(evil), 3e6, bytes32(subId), 1);
    }

    function test_ChargeDoesNotAddFundMovementThroughRegistry() public {
        uint256 subId = _subscribe(alice, planId);
        sm.charge(subId);
        assertEq(usdc.balanceOf(address(reg)), 0);
        assertEq(usdc.balanceOf(merchant), AMOUNT);
    }

    function test_BatchEmitsOneReceiptPerSuccessfulCharge() public {
        uint256 s1 = _subscribe(alice, planId);
        uint256 s2 = _subscribe(bob, planId);
        uint256 s3 = _subscribe(carol, planId);
        _drain(bob); // s2 fails
        uint256[] memory ids = new uint256[](3);
        ids[0] = s1;
        ids[1] = s2;
        ids[2] = s3;

        vm.recordLogs();
        assertEq(sm.chargeBatch(ids), 2);
        Vm.Log[] memory r = _receipts(vm.getRecordedLogs());

        assertEq(r.length, 2);
        _assertReceipt(r[0], 1, alice, merchant, address(usdc), AMOUNT, bytes32(s1), 1);
        _assertReceipt(r[1], 2, carol, merchant, address(usdc), AMOUNT, bytes32(s3), 1);
        assertEq(reg.receiptCount(), 2);
    }

    function test_RepeatedChargesGetDistinctRefsPerSubAndIncreasingIds() public {
        uint256 s1 = _subscribe(alice, planId);
        uint256 s2 = _subscribe(bob, planId);
        sm.charge(s1);
        sm.charge(s2);
        skip(INTERVAL);

        vm.recordLogs();
        sm.charge(s2);
        sm.charge(s1);
        Vm.Log[] memory r = _receipts(vm.getRecordedLogs());
        assertEq(r.length, 2);
        _assertReceipt(r[0], 3, bob, merchant, address(usdc), AMOUNT, bytes32(s2), 1);
        _assertReceipt(r[1], 4, alice, merchant, address(usdc), AMOUNT, bytes32(s1), 1);
    }

    // ---------- failed charges emit no Receipt and burn no id ----------

    function test_LowBalanceEmitsNoReceiptAndConsumesNoId() public {
        uint256 subId = _subscribe(alice, planId);
        _drain(alice);
        vm.recordLogs();
        assertFalse(sm.charge(subId));
        assertEq(_receipts(vm.getRecordedLogs()).length, 0);
        assertEq(reg.receiptCount(), 0);

        // next success takes id 1
        usdc.mint(alice, AMOUNT);
        vm.recordLogs();
        assertTrue(sm.charge(subId));
        Vm.Log[] memory r = _receipts(vm.getRecordedLogs());
        assertEq(r.length, 1);
        _assertReceipt(r[0], 1, alice, merchant, address(usdc), AMOUNT, bytes32(subId), 1);
    }

    function test_LowAllowanceEmitsNoReceiptAndConsumesNoId() public {
        uint256 subId = _subscribe(alice, planId);
        vm.prank(alice);
        usdc.approve(address(sm), AMOUNT - 1);
        vm.recordLogs();
        assertFalse(sm.charge(subId));
        assertEq(_receipts(vm.getRecordedLogs()).length, 0);
        assertEq(reg.receiptCount(), 0);

        vm.prank(alice);
        usdc.approve(address(sm), AMOUNT);
        vm.recordLogs();
        assertTrue(sm.charge(subId));
        Vm.Log[] memory r = _receipts(vm.getRecordedLogs());
        assertEq(r.length, 1);
        assertEq(uint256(r[0].topics[1]), 1);
    }

    function test_FalseReturningTokenEmitsNoReceiptAndConsumesNoId() public {
        uint256 fp = _plan(address(falseTok), AMOUNT, INTERVAL);
        falseTok.mint(alice, 100e6);
        vm.prank(alice);
        falseTok.approve(address(sm), type(uint256).max);
        uint256 badSub = _subscribe(alice, fp);

        vm.recordLogs();
        assertFalse(sm.charge(badSub));
        assertEq(_receipts(vm.getRecordedLogs()).length, 0);
        assertEq(reg.receiptCount(), 0);

        // a following good charge gets id 1
        uint256 goodSub = _subscribe(bob, planId);
        vm.recordLogs();
        assertTrue(sm.charge(goodSub));
        Vm.Log[] memory r = _receipts(vm.getRecordedLogs());
        assertEq(r.length, 1);
        _assertReceipt(r[0], 1, bob, merchant, address(usdc), AMOUNT, bytes32(goodSub), 1);
    }

    function test_BatchOfOnlyFailuresEmitsNoReceipts() public {
        uint256 s1 = _subscribe(alice, planId);
        uint256 s2 = _subscribe(bob, planId);
        _drain(alice);
        vm.prank(bob);
        usdc.approve(address(sm), 0);
        uint256[] memory ids = new uint256[](2);
        ids[0] = s1;
        ids[1] = s2;
        vm.recordLogs();
        assertEq(sm.chargeBatch(ids), 0);
        assertEq(_receipts(vm.getRecordedLogs()).length, 0);
        assertEq(reg.receiptCount(), 0);
    }

    function test_NotDueRevertEmitsNoReceipt() public {
        uint256 subId = _subscribe(alice, planId);
        sm.charge(subId);
        uint64 next = _nextChargeAt(subId);
        vm.expectRevert(abi.encodeWithSelector(SubscriptionManager.NotDueYet.selector, next));
        sm.charge(subId);
        assertEq(reg.receiptCount(), 1);
    }

    // ---------- direct pay & shared ids ----------

    function test_DirectPayEmitsKind0() public {
        vm.startPrank(alice);
        usdc.approve(address(reg), type(uint256).max);
        vm.expectEmit(true, true, true, true, address(reg));
        emit ReceiptRegistry.Receipt(1, alice, merchant, address(usdc), 4e6, bytes32("inv"), 0);
        reg.pay(address(usdc), merchant, 4e6, bytes32("inv"));
        vm.stopPrank();
    }

    function test_IdsSharedAndIncreasingAcrossPayAndCharges() public {
        uint256 subId = _subscribe(alice, planId);
        uint256 sub2 = _subscribe(bob, planId);

        vm.recordLogs();
        assertEq(_pay(carol, 1e6), 1); // pay -> 1
        assertTrue(sm.charge(subId)); // charge -> 2
        assertEq(_pay(carol, 2e6), 3); // pay -> 3
        _drain(bob);
        assertFalse(sm.charge(sub2)); // failed, no id
        usdc.mint(bob, AMOUNT);
        assertTrue(sm.charge(sub2)); // charge -> 4
        assertEq(_pay(alice, 3e6), 5); // pay -> 5

        Vm.Log[] memory r = _receipts(vm.getRecordedLogs());
        assertEq(r.length, 5);
        uint8[5] memory kinds = [uint8(0), 1, 0, 1, 0];
        for (uint256 i; i < 5; ++i) {
            assertEq(uint256(r[i].topics[1]), i + 1, "id sequence");
            (,,, uint8 k) = abi.decode(r[i].data, (address, uint256, bytes32, uint8));
            assertEq(uint256(k), uint256(kinds[i]), "kind sequence");
        }
        _assertReceipt(r[1], 2, alice, merchant, address(usdc), AMOUNT, bytes32(subId), 1);
        _assertReceipt(r[3], 4, bob, merchant, address(usdc), AMOUNT, bytes32(sub2), 1);
        assertEq(reg.receiptCount(), 5);
    }

    function test_FailedDirectPayDoesNotBurnIdBeforeCharge() public {
        address dave = makeAddr("dave"); // no balance / allowance
        vm.prank(dave);
        vm.expectRevert();
        reg.pay(address(usdc), merchant, 1e6, bytes32(0));

        uint256 subId = _subscribe(alice, planId);
        vm.recordLogs();
        sm.charge(subId);
        Vm.Log[] memory r = _receipts(vm.getRecordedLogs());
        assertEq(uint256(r[0].topics[1]), 1);
    }

    // ---------- pause interaction ----------

    function test_PausedChargeRevertsAndEmitsNoReceipt() public {
        uint256 subId = _subscribe(alice, planId);
        vm.prank(owner);
        sm.pause();
        vm.expectRevert();
        sm.charge(subId);
        assertEq(reg.receiptCount(), 0);
    }

    // ---------- fuzz ----------

    function testFuzz_ReceiptCountEqualsSuccessfulChargesPlusPays(uint8 rounds, uint256 seed) public {
        rounds = uint8(bound(rounds, 1, 12));
        uint256 subA = _subscribe(alice, planId);
        uint256 subB = _subscribe(bob, planId);
        uint256 expected;
        for (uint256 i; i < rounds; ++i) {
            uint256 pick = uint256(keccak256(abi.encode(seed, i))) % 4;
            if (pick == 0) {
                _pay(carol, 1e6);
                ++expected;
            } else if (pick == 1) {
                try sm.charge(subA) returns (bool ok) {
                    if (ok) ++expected;
                } catch {}
            } else if (pick == 2) {
                try sm.charge(subB) returns (bool ok) {
                    if (ok) ++expected;
                } catch {}
            } else {
                skip(INTERVAL);
            }
        }
        assertEq(reg.receiptCount(), expected);
    }
}
