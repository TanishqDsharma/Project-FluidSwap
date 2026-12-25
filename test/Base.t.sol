// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {Test} from "forge-std/Test.sol";
import {Exchange} from "../src/Exchange.sol";
import {Factory} from "../src/Factory.sol";
import {MockERC20} from "./mocks/MockERC20.sol";

/// @notice Shared setup: a factory, one token and its empty exchange.
abstract contract Base is Test {
    uint256 internal constant MIN_LIQUIDITY = 1000;
    address internal constant DEAD = 0x000000000000000000000000000000000000dEaD;

    Factory internal factory;
    MockERC20 internal token;
    Exchange internal exchange;

    address internal lp = makeAddr("lp");
    address internal trader = makeAddr("trader");
    address internal recipient = makeAddr("recipient");
    uint256 internal deadline;

    function setUp() public virtual {
        vm.warp(1_700_000_000);
        deadline = block.timestamp;
        factory = new Factory();
        token = new MockERC20("Token A", "TKA", 18);
        exchange = Exchange(factory.createExchange(address(token)));
    }

    /// @dev Gives `who` ETH and tokens, and approves `ex` to spend the tokens.
    function _fund(address who, Exchange ex, uint256 ethAmount, uint256 tokenAmount) internal {
        vm.deal(who, who.balance + ethAmount);
        MockERC20 t = MockERC20(ex.tokenAddress());
        t.mint(who, tokenAmount);
        vm.prank(who);
        t.approve(address(ex), type(uint256).max);
    }

    /// @dev Makes `lp` deposit exactly these amounts into an empty exchange.
    function _seed(Exchange ex, uint256 ethAmount, uint256 tokenAmount) internal {
        _fund(lp, ex, ethAmount, tokenAmount);
        vm.prank(lp);
        ex.addLiquidity{value: ethAmount}(0, tokenAmount, deadline);
    }
}
