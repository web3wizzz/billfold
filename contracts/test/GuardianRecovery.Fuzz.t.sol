// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {BillfoldAccount} from "../BillfoldAccount.sol";
import {GuardianRecovery} from "../GuardianRecovery.sol";
import {GuardianRecoveryTestBase} from "./GuardianRecovery.Base.t.sol";

contract GuardianRecoveryFuzzTest is GuardianRecoveryTestBase {
    function testFuzz_RecoveryDelayBoundary(uint32 rd, uint32 extra) public {
        rd = uint32(bound(rd, 1 days, 30 days));
        _setGuardians(_arr(g1), 1, D2, rd);
        _initiate(g1, k3, _keys());
        uint64 at = _ts() + rd;
        assertEq(account.getRecovery(1).executableAt, at);

        vm.warp(at - 1);
        vm.expectRevert(abi.encodeWithSelector(GuardianRecovery.RecoveryNotReady.selector, at));
        account.executeRecovery(1);

        vm.warp(uint256(at) + bound(extra, 0, 365 days));
        account.executeRecovery(1);
        assertTrue(account.isSigner(k3));
    }

    function testFuzz_GuardianChangeDelayBoundary(uint32 cd, uint32 extra) public {
        cd = uint32(bound(cd, 1 days, 30 days));
        _setGuardians(_arr(g1), 1, cd, D2);
        vm.prank(ENTRY_POINT);
        account.queueGuardianChange(_arr(g2), 1, D2, D2);
        uint64 at = _ts() + cd;
        assertEq(account.getPendingGuardianChange().executableAt, at);

        vm.warp(at - 1);
        vm.expectRevert(abi.encodeWithSelector(GuardianRecovery.GuardianChangeNotReady.selector, at));
        account.executeGuardianChange();

        vm.warp(uint256(at) + bound(extra, 0, 365 days));
        account.executeGuardianChange();
        assertTrue(account.isGuardian(g2));
        assertFalse(account.isGuardian(g1));
    }

    function testFuzz_OutOfRangeDelaysRevert(uint32 d, bool changeSlot) public {
        d = uint32(d % 2 == 0 ? bound(d, 0, 1 days - 1) : bound(d, 30 days + 1, type(uint32).max));
        address[] memory gs = _arr(g1);
        _asEntryPoint();
        vm.expectRevert(GuardianRecovery.InvalidGuardianDelay.selector);
        account.queueGuardianChange(gs, 1, changeSlot ? d : D2, changeSlot ? D2 : d);
    }

    function testFuzz_InRangeDelaysAccepted(uint32 cd, uint32 rd) public {
        cd = uint32(bound(cd, 1 days, 30 days));
        rd = uint32(bound(rd, 1 days, 30 days));
        address[] memory gs = _arr(g1);
        _asEntryPoint();
        account.queueGuardianChange(gs, 1, cd, rd);
        assertEq(account.getPendingGuardianChange().changeDelay, cd);
        assertEq(account.getPendingGuardianChange().recoveryDelay, rd);
    }

    /// @dev Recovery succeeds iff the post-recovery signer count still meets the threshold, and the account
    /// never ends with zero signers or fewer signers than its threshold.
    function testFuzz_SignerCountNeverZeroThroughRecovery(uint8 extras, uint8 thrSeed, uint8 mask, uint256 newSeed)
        public
    {
        uint256 nExtra = bound(extras, 0, 4);
        uint256 n = 1 + nExtra;
        bytes[] memory all = new bytes[](n);
        all[0] = k1;
        for (uint256 i = 1; i < n; ++i) {
            all[i] = abi.encodePacked(address(uint160(0x5000 + i)));
            _addSignerEP(all[i]);
        }
        uint64 t = uint64(bound(thrSeed, 1, n));
        _asEntryPoint();
        account.setThreshold(t);
        _setGuardians(_arr(g1), 1);

        uint256 rmLen;
        for (uint256 i; i < n; ++i) {
            if ((mask >> i) & 1 == 1) ++rmLen;
        }
        bytes[] memory rm = new bytes[](rmLen);
        uint256 j;
        for (uint256 i; i < n; ++i) {
            if ((mask >> i) & 1 == 1) rm[j++] = all[i];
        }
        bytes memory newSigner = abi.encodePacked(address(uint160(0x9000 + bound(newSeed, 0, 1000))));

        bool shouldSucceed = n + 1 - rmLen >= t;
        bool ok;
        vm.prank(g1);
        try account.initiateRecovery(newSigner, rm) returns (uint256 id) {
            skip(D2);
            account.executeRecovery(id);
            ok = true;
        } catch {}
        assertEq(ok, shouldSucceed);
        if (ok) {
            assertEq(account.getSignerCount(), n + 1 - rmLen);
            assertTrue(account.isSigner(newSigner));
        } else {
            assertEq(account.getSignerCount(), n);
        }
        assertGe(account.getSignerCount(), 1);
        assertGe(account.getSignerCount(), account.threshold());
    }
}

/// @dev Randomly drives guardian and owner actions; every call is wrapped so reverts are non-fatal.
contract RecoveryHandler is Test {
    address internal constant EP = 0x0000000071727De22E5E9d8BAf0edAc6f37da032;
    BillfoldAccount public account;
    address[] internal guardians;
    uint256 public initiates;
    uint256 public executes;
    bytes[] internal pool; // candidate signer keys (includes the account's initial signer at index 0)

    constructor(BillfoldAccount account_, address[] memory guardians_, bytes[] memory pool_) {
        account = account_;
        guardians = guardians_;
        pool = pool_;
    }

    function initiate(uint256 gSeed, uint256 newSeed, uint256 mask) external {
        bytes memory newSigner = pool[newSeed % pool.length];
        uint256 len;
        bytes[] memory tmp = new bytes[](pool.length);
        for (uint256 i; i < pool.length; ++i) {
            if ((mask >> i) & 1 == 1 && account.isSigner(pool[i]) && keccak256(pool[i]) != keccak256(newSigner)) {
                tmp[len++] = pool[i];
            }
        }
        bytes[] memory rm = new bytes[](len);
        for (uint256 i; i < len; ++i) rm[i] = tmp[i];
        vm.prank(guardians[gSeed % guardians.length]);
        try account.initiateRecovery(newSigner, rm) returns (uint256) { ++initiates; } catch {}
    }

    /// @dev Picks an id in [1, recoveryCount + 1] so unknown ids are exercised too.
    function _pickId(uint256 idSeed) internal view returns (uint256) {
        return 1 + (idSeed % (account.recoveryCount() + 1));
    }

    function support(uint256 gSeed, uint256 idSeed) external {
        vm.prank(guardians[gSeed % guardians.length]);
        try account.supportRecovery(_pickId(idSeed)) {} catch {}
    }

    function execute(uint256 warpBy, uint256 idSeed) external {
        skip(bound(warpBy, 0, 3 days));
        try account.executeRecovery(_pickId(idSeed)) { ++executes; } catch {}
    }

    function cancel(uint256 idSeed) external {
        vm.prank(EP);
        try account.cancelRecovery(_pickId(idSeed)) {} catch {}
    }

    function addSigner(uint256 seed) external {
        bytes[] memory ks = new bytes[](1);
        ks[0] = pool[seed % pool.length];
        vm.prank(EP);
        try account.addSigners(ks) {} catch {}
    }

    function removeSigner(uint256 seed) external {
        bytes[] memory ks = new bytes[](1);
        ks[0] = pool[seed % pool.length];
        vm.prank(EP);
        try account.removeSigners(ks) {} catch {}
    }

    function setThreshold(uint256 seed) external {
        vm.prank(EP);
        try account.setThreshold(uint64(bound(seed, 1, pool.length))) {} catch {}
    }
}

contract GuardianRecoveryInvariantTest is GuardianRecoveryTestBase {
    RecoveryHandler internal handler;

    function setUp() public override {
        super.setUp();
        _setGuardians(_arr(g1, g2, g3), 2);
        vm.deal(address(account), 1 ether);
        usdc.mint(address(account), 100e6);

        bytes[] memory pool = new bytes[](6);
        pool[0] = k1;
        for (uint256 i = 1; i < 6; ++i) pool[i] = abi.encodePacked(address(uint160(0x7000 + i)));
        handler = new RecoveryHandler(account, _arr(g1, g2, g3), pool);
        targetContract(address(handler));
    }

    /// @dev Non-vacuity: the fuzzer must actually reach successful recovery initiation/execution.
    function afterInvariant() public view {
        assertGt(handler.initiates(), 0);
    }

    function invariant_SignerCountNeverZeroAndMeetsThreshold() public view {
        assertGe(account.getSignerCount(), 1);
        assertGe(account.threshold(), 1);
        assertGe(account.getSignerCount(), account.threshold());
    }

    function invariant_RecoveryNeverMovesFundsOrChangesGuardians() public view {
        assertEq(address(account).balance, 1 ether);
        assertEq(usdc.balanceOf(address(account)), 100e6);
        (address[] memory gs, uint8 t) = account.getGuardians();
        assertEq(gs.length, 3);
        assertEq(t, 2);
        assertEq(account.guardianChangeDelay(), D2);
        assertEq(account.recoveryDelay(), D2);
    }
}
