// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {MockERC20} from "./MockERC20.sol";

interface ITokenHook {
    function onTokensLeaving() external;
}

/// @notice Calls the sender before its tokens move, like ERC-777. Uniswap V1 pools were drained this way.
contract HookToken is MockERC20 {
    mapping(address => bool) public hooked;

    constructor() MockERC20("Hook Token", "HOOK", 18) {}

    function register() external {
        hooked[msg.sender] = true;
    }

    function _update(address from, address to, uint256 value) internal override {
        if (hooked[from]) ITokenHook(from).onTokensLeaving();
        super._update(from, to, value);
    }
}

/// @notice Burns a percentage of every transfer once the fee is switched on.
contract FeeToken is MockERC20 {
    uint256 public feePercent;

    constructor() MockERC20("Fee Token", "FEE", 18) {}

    function setFeePercent(uint256 feePercent_) external {
        feePercent = feePercent_;
    }

    function _update(address from, address to, uint256 value) internal override {
        uint256 fee = from == address(0) || to == address(0) ? 0 : (value * feePercent) / 100;
        super._update(from, to, value - fee);
        if (fee > 0) super._update(from, address(0), fee);
    }
}

/// @notice Transfers return nothing, like USDT.
contract NoReturnToken {
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
    }

    function approve(address spender, uint256 amount) external {
        allowance[msg.sender][spender] = amount;
    }

    function transfer(address to, uint256 amount) external {
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;
    }

    function transferFrom(address from, address to, uint256 amount) external {
        allowance[from][msg.sender] -= amount;
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
    }
}

/// @notice Moves nothing and returns false instead of reverting.
contract FalseReturnToken {
    function balanceOf(address) external pure returns (uint256) {
        return 1 ether;
    }

    function transfer(address, uint256) external pure returns (bool) {
        return false;
    }

    function transferFrom(address, address, uint256) external pure returns (bool) {
        return false;
    }
}
