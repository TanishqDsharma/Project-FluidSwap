// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {MockERC20} from "../mocks/MockERC20.sol";
import {Base} from "../Base.t.sol";

/// @notice One test for each bug found in the first version of FluidSwap V1.
contract RegressionTest is Base {
    /// createExchange declared a return value but never set it.
    function test_CreateExchange_ReturnsTheNewAddress() public {
        MockERC20 other = new MockERC20("Token B", "TKB", 18);
        address created = factory.createExchange(address(other));
        assertTrue(created != address(0));
        assertEq(created, factory.getExchange(address(other)));
    }

    /// One token unit sent to a new pool made every later deposit divide by zero.
    function test_TokensSentEarly_DoNotBlockTheFirstDeposit() public {
        token.mint(address(exchange), 1);
        _seed(exchange, 1 ether, 10 ether);

        assertEq(exchange.balanceOf(lp), 1 ether - MIN_LIQUIDITY);
        assertEq(token.balanceOf(address(exchange)), 10 ether + 1);

        vm.deal(trader, 0.1 ether);
        vm.prank(trader);
        assertGt(exchange.ethToTokenSwapInput{value: 0.1 ether}(1, deadline), 0);
    }

    /// The ETH to token quote used the two reserves the wrong way round.
    function test_EthToTokenQuote_EqualsThePayout() public {
        _seed(exchange, 1000 ether, 2000 ether);
        uint256 quoted = exchange.getEthToTokenInputPrice(1 ether);

        vm.deal(trader, 1 ether);
        vm.prank(trader);
        exchange.ethToTokenSwapInput{value: 1 ether}(0, deadline);

        assertEq(token.balanceOf(trader), quoted);
        assertGt(quoted, 1.9 ether);
    }
}
