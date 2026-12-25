// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {Test} from "forge-std/Test.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";
import {Exchange} from "../../src/Exchange.sol";
import {MockERC20} from "../mocks/MockERC20.sol";

/// @notice Makes random but valid calls to two exchanges as three actors.
/// After every call it checks that no LP token in either exchange lost value.
contract Handler is Test {
    Exchange[2] public pools;
    address[3] public actors = [makeAddr("alice"), makeAddr("bob"), makeAddr("carol")];

    struct Snapshot {
        uint256 k;
        uint256 supply;
    }

    constructor(Exchange a, Exchange b) {
        pools = [a, b];
        for (uint256 i; i < actors.length; ++i) {
            vm.deal(actors[i], 1e6 ether);
            for (uint256 j; j < pools.length; ++j) {
                MockERC20 t = _token(pools[j]);
                t.mint(actors[i], 1e9 ether);
                vm.prank(actors[i]);
                t.approve(address(pools[j]), type(uint256).max);
            }
        }
    }

    /// @dev LP value is measured as sqrt(ETH x tokens) / supply. Squared, "did not fall" becomes
    ///      kAfter * supplyBefore^2 >= kBefore * supplyAfter^2, compared as 512-bit numbers.
    modifier lpValueNeverFalls() {
        Snapshot[2] memory before = [_snapshot(pools[0]), _snapshot(pools[1])];
        _;
        for (uint256 i; i < pools.length; ++i) {
            Snapshot memory current = _snapshot(pools[i]);
            (uint256 newHigh, uint256 newLow) = Math.mul512(current.k, before[i].supply * before[i].supply);
            (uint256 oldHigh, uint256 oldLow) = Math.mul512(before[i].k, current.supply * current.supply);
            assertTrue(newHigh > oldHigh || (newHigh == oldHigh && newLow >= oldLow), "LP tokens lost value");
        }
    }

    // --------------------------------------------------------------- liquidity

    function addLiquidity(uint256 who, uint256 which, uint256 ethIn) external lpValueNeverFalls {
        (address actor, Exchange pool) = _pick(who, which);
        ethIn = bound(ethIn, 1, 1000 ether);
        uint256 tokensNeeded = (ethIn * _token(pool).balanceOf(address(pool))) / address(pool).balance + 1;
        vm.assume(ethIn <= actor.balance && tokensNeeded <= _token(pool).balanceOf(actor));
        vm.assume((ethIn * pool.totalSupply()) / address(pool).balance > 0);
        vm.prank(actor);
        pool.addLiquidity{value: ethIn}(1, tokensNeeded, block.timestamp);
    }

    function removeLiquidity(uint256 who, uint256 which, uint256 amount) external lpValueNeverFalls {
        (address actor, Exchange pool) = _pick(who, which);
        uint256 held = pool.balanceOf(actor);
        vm.assume(held > 0);
        vm.prank(actor);
        pool.removeLiquidity(bound(amount, 1, held), 0, 0, block.timestamp);
    }

    // ------------------------------------------------------------------- swaps

    function ethToTokenInput(uint256 who, uint256 which, uint256 ethIn) external lpValueNeverFalls {
        (address actor, Exchange pool) = _pick(who, which);
        ethIn = bound(ethIn, 1, 1000 ether);
        vm.assume(ethIn <= actor.balance);
        uint256 quoted = pool.getEthToTokenInputPrice(ethIn);
        vm.assume(quoted > 0);
        vm.prank(actor);
        pool.ethToTokenSwapInput{value: ethIn}(quoted, block.timestamp);
    }

    function ethToTokenOutput(uint256 who, uint256 which, uint256 tokensOut) external lpValueNeverFalls {
        (address actor, Exchange pool) = _pick(who, which);
        tokensOut = bound(tokensOut, 1, _token(pool).balanceOf(address(pool)) / 2);
        uint256 quoted = pool.getEthToTokenOutputPrice(tokensOut);
        vm.assume(quoted <= actor.balance);
        vm.prank(actor);
        pool.ethToTokenSwapOutput{value: quoted}(tokensOut, block.timestamp);
    }

    function tokenToEthInput(uint256 who, uint256 which, uint256 tokensIn) external lpValueNeverFalls {
        (address actor, Exchange pool) = _pick(who, which);
        tokensIn = bound(tokensIn, 1, 100_000 ether);
        vm.assume(tokensIn <= _token(pool).balanceOf(actor));
        uint256 quoted = pool.getTokenToEthInputPrice(tokensIn);
        vm.assume(quoted > 0);
        vm.prank(actor);
        pool.tokenToEthSwapInput(tokensIn, quoted, block.timestamp);
    }

    function tokenToEthOutput(uint256 who, uint256 which, uint256 ethOut) external lpValueNeverFalls {
        (address actor, Exchange pool) = _pick(who, which);
        ethOut = bound(ethOut, 1, address(pool).balance / 2);
        uint256 quoted = pool.getTokenToEthOutputPrice(ethOut);
        vm.assume(quoted <= _token(pool).balanceOf(actor));
        vm.prank(actor);
        pool.tokenToEthSwapOutput(ethOut, quoted, block.timestamp);
    }

    function tokenToTokenInput(uint256 who, uint256 which, uint256 tokensIn) external lpValueNeverFalls {
        (address actor, Exchange pool) = _pick(who, which);
        Exchange other = _other(pool);
        tokensIn = bound(tokensIn, 1, 100_000 ether);
        vm.assume(tokensIn <= _token(pool).balanceOf(actor));
        uint256 ethBetween = pool.getTokenToEthInputPrice(tokensIn);
        vm.assume(ethBetween > 0 && other.getEthToTokenInputPrice(ethBetween) > 0);
        address tokenOut = other.tokenAddress();
        vm.prank(actor);
        pool.tokenToTokenSwapInput(tokensIn, 1, 1, block.timestamp, tokenOut);
    }

    function tokenToTokenOutput(uint256 who, uint256 which, uint256 tokensOut) external lpValueNeverFalls {
        (address actor, Exchange pool) = _pick(who, which);
        Exchange other = _other(pool);
        tokensOut = bound(tokensOut, 1, _token(other).balanceOf(address(other)) / 2);
        uint256 ethBetween = other.getEthToTokenOutputPrice(tokensOut);
        vm.assume(ethBetween < address(pool).balance);
        uint256 quoted = pool.getTokenToEthOutputPrice(ethBetween);
        vm.assume(quoted <= _token(pool).balanceOf(actor));
        address tokenOut = other.tokenAddress();
        vm.prank(actor);
        pool.tokenToTokenSwapOutput(tokensOut, quoted, ethBetween, block.timestamp, tokenOut);
    }

    // ------------------------------------------------------------------- gifts

    /// @dev Moves assets into a pool without calling it. ETH can arrive this way through `selfdestruct`.
    function gift(uint256 who, uint256 which, uint256 ethAmount, uint256 tokenAmount) external lpValueNeverFalls {
        (address actor, Exchange pool) = _pick(who, which);
        ethAmount = bound(ethAmount, 0, actor.balance / 1000);
        tokenAmount = bound(tokenAmount, 0, _token(pool).balanceOf(actor) / 1000);
        vm.deal(actor, actor.balance - ethAmount);
        vm.deal(address(pool), address(pool).balance + ethAmount);
        MockERC20 t = _token(pool);
        vm.prank(actor);
        assertTrue(t.transfer(address(pool), tokenAmount));
    }

    // ----------------------------------------------------------------- helpers

    function actorCount() external view returns (uint256) {
        return actors.length;
    }

    function _pick(uint256 who, uint256 which) private view returns (address, Exchange) {
        return (actors[who % actors.length], pools[which % pools.length]);
    }

    function _other(Exchange pool) private view returns (Exchange) {
        return pool == pools[0] ? pools[1] : pools[0];
    }

    function _token(Exchange pool) private view returns (MockERC20) {
        return MockERC20(pool.tokenAddress());
    }

    function _snapshot(Exchange pool) private view returns (Snapshot memory) {
        return Snapshot(address(pool).balance * _token(pool).balanceOf(address(pool)), pool.totalSupply());
    }
}
