// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {BillfoldAccountTestBase} from "./BillfoldAccount.Base.t.sol";
import {BillfoldAccount} from "../BillfoldAccount.sol";
import {MockERC1271Guardian} from "./MockERC1271Guardian.sol";

abstract contract GuardianRecoveryTestBase is BillfoldAccountTestBase {
    bytes1 internal constant UP_UV = 0x05;
    bytes32 internal constant OP_HASH = keccak256("guardianUserOpHash");
    uint32 internal constant D2 = 2 days;

    uint256 internal pk3 = 0xC0DE;
    bytes32 internal qx3;
    bytes32 internal qy3;
    bytes internal k1;
    bytes internal k2;
    bytes internal k3;

    uint256 internal gpk1 = 0x6101;
    uint256 internal gpk2 = 0x6102;
    uint256 internal gpk3 = 0x6103;
    uint256 internal phrasePk = 0x9A55;
    uint256 internal cgOwnerPk = 0xC6C6;
    uint256 internal attackerPk = 0xBAD;
    address internal g1;
    address internal g2;
    address internal g3;
    address internal phrase;
    address internal attacker;
    address internal relayer = makeAddr("relayer");
    MockERC1271Guardian internal cg;

    function setUp() public virtual override {
        super.setUp();
        (uint256 x3, uint256 y3) = vm.publicKeyP256(pk3);
        qx3 = bytes32(x3);
        qy3 = bytes32(y3);
        k1 = _key1();
        k2 = _key2();
        k3 = factory.signerKey(qx3, qy3);
        g1 = vm.addr(gpk1);
        g2 = vm.addr(gpk2);
        g3 = vm.addr(gpk3);
        phrase = vm.addr(phrasePk);
        attacker = vm.addr(attackerPk);
        cg = new MockERC1271Guardian(vm.addr(cgOwnerPk));
    }

    // ---------- array builders ----------

    function _arr(address a) internal pure returns (address[] memory r) {
        r = new address[](1);
        r[0] = a;
    }

    function _arr(address a, address b) internal pure returns (address[] memory r) {
        r = new address[](2);
        r[0] = a;
        r[1] = b;
    }

    function _arr(address a, address b, address c) internal pure returns (address[] memory r) {
        r = new address[](3);
        r[0] = a;
        r[1] = b;
        r[2] = c;
    }

    function _keys() internal pure returns (bytes[] memory r) {
        r = new bytes[](0);
    }

    function _keys(bytes memory a) internal pure returns (bytes[] memory r) {
        r = new bytes[](1);
        r[0] = a;
    }

    function _keys(bytes memory a, bytes memory b) internal pure returns (bytes[] memory r) {
        r = new bytes[](2);
        r[0] = a;
        r[1] = b;
    }

    // ---------- owner-action helpers (entry point) ----------

    function _setGuardiansOn(BillfoldAccount acct, address[] memory gs, uint8 t, uint32 cd, uint32 rd) internal {
        vm.prank(ENTRY_POINT);
        acct.queueGuardianChange(gs, t, cd, rd);
        skip(acct.guardianChangeDelay());
        acct.executeGuardianChange();
    }

    function _setGuardians(address[] memory gs, uint8 t, uint32 cd, uint32 rd) internal {
        _setGuardiansOn(account, gs, t, cd, rd);
    }

    function _setGuardians(address[] memory gs, uint8 t) internal {
        _setGuardiansOn(account, gs, t, D2, D2);
    }

    function _addSignerEP(bytes memory key) internal {
        bytes[] memory ks = _keys(key);
        vm.prank(ENTRY_POINT);
        account.addSigners(ks);
    }

    function _removeSignerEP(bytes memory key) internal {
        bytes[] memory ks = _keys(key);
        vm.prank(ENTRY_POINT);
        account.removeSigners(ks);
    }

    // ---------- guardian-action helpers ----------

    function _initiate(address g, bytes memory newSigner, bytes[] memory rm) internal returns (uint256) {
        vm.prank(g);
        return account.initiateRecovery(newSigner, rm);
    }

    function _support(address g, uint256 id) internal {
        vm.prank(g);
        account.supportRecovery(id);
    }

    function _sign(uint256 pk, bytes32 digest) internal pure returns (bytes memory) {
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(pk, digest);
        return abi.encodePacked(r, s, v);
    }

    function _validateWith(uint256 pk, bytes memory key) internal returns (uint256) {
        return _validate(account, OP_HASH, _wrap(key, _webauthn(pk, OP_HASH, UP_UV)));
    }

    function _ts() internal view returns (uint64) {
        return uint64(block.timestamp);
    }
}
