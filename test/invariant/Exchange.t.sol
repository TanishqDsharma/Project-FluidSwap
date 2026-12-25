// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {Exchange} from "../../src/Exchange.sol";
import {MockERC20} from "../mocks/MockERC20.sol";
import {Base} from "../Base.t.sol";
import {Handler} from "./Handler.sol";

contract ExchangeInvariantTest is Base {
    MockERC20 internal tokenB;
    Exchange internal exchangeB;
    Handler internal handler;
    uint256 internal totalEth;

    function setUp() public override {
        super.setUp();
        tokenB = new MockERC20("Token B", "TKB", 18);
        exchangeB = Exchange(factory.createExchange(address(tokenB)));
        _seed(exchange, 100 ether, 10_000 ether);
        _seed(exchangeB, 50 ether, 200_000 ether);

        handler = new Handler(exchange, exchangeB);
        totalEth = _allEth();
        targetContract(address(handler));
    }

    /// Checked inside the handler after every call: no action by anyone lowers the value of an LP token.
    function invariant_LpTokensAlwaysAddUp() public view {
        _checkSupply(exchange);
        _checkSupply(exchangeB);
    }

    function invariant_AssetsAreConserved() public view {
        assertEq(_allEth(), totalEth, "ETH appeared or got stuck");
        assertEq(address(factory).balance, 0);
        _checkTokens(exchange, token);
        _checkTokens(exchangeB, tokenB);
    }

    /// At the end of each run everyone leaves. All of them must be able to, and the pools must stay usable.
    function afterInvariant() public {
        _everyoneLeaves(exchange);
        _everyoneLeaves(exchangeB);
    }

    function _everyoneLeaves(Exchange pool) private {
        _leave(pool, lp);
        for (uint256 i; i < handler.actorCount(); ++i) {
            _leave(pool, handler.actors(i));
        }
        assertEq(pool.totalSupply(), MIN_LIQUIDITY);
        assertGt(address(pool).balance, 0);
        assertGt(MockERC20(pool.tokenAddress()).balanceOf(address(pool)), 0);
    }

    function _leave(Exchange pool, address who) private {
        uint256 held = pool.balanceOf(who);
        if (held == 0) return;
        vm.prank(who);
        pool.removeLiquidity(held, 0, 0, block.timestamp);
    }

    function _checkSupply(Exchange pool) private view {
        uint256 sum = pool.balanceOf(DEAD) + pool.balanceOf(lp);
        for (uint256 i; i < handler.actorCount(); ++i) {
            sum += pool.balanceOf(handler.actors(i));
        }
        assertEq(pool.balanceOf(DEAD), MIN_LIQUIDITY);
        assertEq(sum, pool.totalSupply());
    }

    function _checkTokens(Exchange pool, MockERC20 t) private view {
        uint256 sum = t.balanceOf(address(pool)) + t.balanceOf(lp);
        for (uint256 i; i < handler.actorCount(); ++i) {
            sum += t.balanceOf(handler.actors(i));
        }
        assertEq(sum, t.totalSupply(), "tokens got stuck");
    }

    function _allEth() private view returns (uint256 sum) {
        sum = address(exchange).balance + address(exchangeB).balance + lp.balance;
        for (uint256 i; i < handler.actorCount(); ++i) {
            sum += handler.actors(i).balance;
        }
    }
}
