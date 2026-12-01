// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

/// @dev Simple 6-decimal ERC-20 with open mint, used as the allowlisted "USDC".
contract MockERC20 is ERC20 {
    uint8 private immutable _dec;

    constructor(string memory n, string memory s, uint8 d) ERC20(n, s) {
        _dec = d;
    }

    function decimals() public view override returns (uint8) {
        return _dec;
    }

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }
}

/// @dev Malicious token: during the first transferFrom after arming, it re-enters `target` with `payload`.
contract ReentrantToken is MockERC20 {
    address public target;
    bytes public payload;
    bool public attempted;
    bool public reentrySucceeded;
    bytes public reentryReturn;

    constructor() MockERC20("Evil", "EVIL", 6) {}

    function arm(address t, bytes calldata p) external {
        target = t;
        payload = p;
        attempted = false;
        reentrySucceeded = false;
        delete reentryReturn;
    }

    function transferFrom(address from, address to, uint256 amount) public override returns (bool) {
        if (target != address(0) && !attempted) {
            attempted = true;
            (bool ok, bytes memory ret) = target.call(payload);
            reentrySucceeded = ok;
            reentryReturn = ret;
        }
        return super.transferFrom(from, to, amount);
    }
}

/// @dev Token whose transferFrom reports failure by returning false (no state change).
contract FalseToken is MockERC20 {
    constructor() MockERC20("False", "FALSE", 6) {}

    function transferFrom(address, address, uint256) public pure override returns (bool) {
        return false;
    }
}
