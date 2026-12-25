// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {Exchange} from "../../src/Exchange.sol";
import {MockERC20} from "../mocks/MockERC20.sol";
import {Base} from "../Base.t.sol";

/// @notice Random pools and trade sizes. Subclasses pick the token's decimals.
abstract contract ExchangeFuzz is Base {
    MockERC20 internal t;
    Exchange internal pool;
    uint256 internal ethReserve;
    uint256 internal tokenReserve;

    function _decimals() internal pure virtual returns (uint8);

    function setUp() public override {
        super.setUp();
        t = new MockERC20("Fuzz Token", "FUZZ", _decimals());
        pool = Exchange(factory.createExchange(address(t)));
    }

    /// @dev 0.001 to 1 million ETH against 1 to 1 trillion tokens.
    modifier randomPool(uint256 ethSeed, uint256 tokenSeed) {
        ethReserve = bound(ethSeed, 0.001 ether, 1e6 ether);
        tokenReserve = bound(tokenSeed, 10 ** _decimals(), 1e12 * 10 ** _decimals());
        _seed(pool, ethReserve, tokenReserve);
        uint256 kBefore = address(pool).balance * t.balanceOf(address(pool));
        _;
        assertGe(address(pool).balance * t.balanceOf(address(pool)), kBefore, "k fell");
    }

    function testFuzz_EthToTokenInput_MatchesQuote(uint256 a, uint256 b, uint256 ethIn) public randomPool(a, b) {
        ethIn = bound(ethIn, 1, 1e6 ether);
        uint256 quoted = pool.getEthToTokenInputPrice(ethIn);
        vm.assume(quoted > 0);
        vm.deal(trader, ethIn);
        vm.prank(trader);
        assertEq(pool.ethToTokenSwapInput{value: ethIn}(quoted, deadline), quoted);
        assertEq(t.balanceOf(trader), quoted);
    }

    function testFuzz_EthToTokenOutput_MatchesQuote(uint256 a, uint256 b, uint256 tokensOut, uint256 extra)
        public
        randomPool(a, b)
    {
        tokensOut = bound(tokensOut, 1, tokenReserve - 1);
        extra = bound(extra, 0, 1e6 ether);
        uint256 quoted = pool.getEthToTokenOutputPrice(tokensOut);
        vm.deal(trader, quoted + extra);
        vm.prank(trader);
        assertEq(pool.ethToTokenSwapOutput{value: quoted + extra}(tokensOut, deadline), quoted);
        assertEq(t.balanceOf(trader), tokensOut);
        assertEq(trader.balance, extra);
    }

    function testFuzz_TokenToEthInput_MatchesQuote(uint256 a, uint256 b, uint256 tokensIn) public randomPool(a, b) {
        tokensIn = bound(tokensIn, 1, 1e12 * 10 ** _decimals());
        uint256 quoted = pool.getTokenToEthInputPrice(tokensIn);
        vm.assume(quoted > 0);
        _fund(trader, pool, 0, tokensIn);
        vm.prank(trader);
        assertEq(pool.tokenToEthSwapInput(tokensIn, quoted, deadline), quoted);
        assertEq(trader.balance, quoted);
    }

    function testFuzz_TokenToEthOutput_MatchesQuote(uint256 a, uint256 b, uint256 ethOut) public randomPool(a, b) {
        ethOut = bound(ethOut, 1, ethReserve - 1);
        uint256 quoted = pool.getTokenToEthOutputPrice(ethOut);
        _fund(trader, pool, 0, quoted);
        vm.prank(trader);
        assertEq(pool.tokenToEthSwapOutput(ethOut, quoted, deadline), quoted);
        assertEq(trader.balance, ethOut);
        assertEq(t.balanceOf(trader), 0);
    }

    /// Paying the exact-output price as an exact input buys at least that output, and overpays by at most 1 unit.
    function testFuzz_OutputPrice_IsEnoughAndTight(uint256 a, uint256 b, uint256 tokensOut) public randomPool(a, b) {
        tokensOut = bound(tokensOut, 1, tokenReserve - 1);
        uint256 price = pool.getEthToTokenOutputPrice(tokensOut);
        // Buying nearly the whole reserve can cost more ETH than exists, which overflows the second quote.
        vm.assume(price <= 200_000_000 ether);
        assertGe(pool.getEthToTokenInputPrice(price), tokensOut);
        if (price > 2) assertLt(pool.getEthToTokenInputPrice(price - 2), tokensOut);
    }

    function testFuzz_EthRoundTrip_NeverProfits(uint256 a, uint256 b, uint256 ethIn) public randomPool(a, b) {
        ethIn = bound(ethIn, 1, 1e6 ether);
        vm.assume(pool.getEthToTokenInputPrice(ethIn) > 0);
        _fund(trader, pool, ethIn, 0);
        vm.startPrank(trader);
        uint256 bought = pool.ethToTokenSwapInput{value: ethIn}(0, deadline);
        if (pool.getTokenToEthInputPrice(bought) > 0) pool.tokenToEthSwapInput(bought, 0, deadline);
        vm.stopPrank();
        assertLt(trader.balance, ethIn);
    }

    function testFuzz_TokenRoundTrip_NeverProfits(uint256 a, uint256 b, uint256 tokensIn) public randomPool(a, b) {
        tokensIn = bound(tokensIn, 1, 1e12 * 10 ** _decimals());
        vm.assume(pool.getTokenToEthInputPrice(tokensIn) > 0);
        _fund(trader, pool, 0, tokensIn);
        vm.startPrank(trader);
        uint256 bought = pool.tokenToEthSwapInput(tokensIn, 0, deadline);
        if (pool.getEthToTokenInputPrice(bought) > 0) pool.ethToTokenSwapInput{value: bought}(0, deadline);
        vm.stopPrank();
        assertLt(t.balanceOf(trader), tokensIn);
    }

    function testFuzz_AddThenRemove_NeverProfits(uint256 a, uint256 b, uint256 ethIn, uint256 gift)
        public
        randomPool(a, b)
    {
        ethIn = bound(ethIn, 1, 1e6 ether);
        // A gift makes LP tokens worth an uneven amount, so the divisions have remainders.
        gift = bound(gift, 0, 1e6 ether);
        vm.deal(address(pool), address(pool).balance + gift);
        vm.assume((ethIn * pool.totalSupply()) / address(pool).balance > 0);

        uint256 tokensNeeded = (ethIn * t.balanceOf(address(pool))) / address(pool).balance + 1;
        _fund(trader, pool, ethIn, tokensNeeded);
        vm.startPrank(trader);
        uint256 minted = pool.addLiquidity{value: ethIn}(0, tokensNeeded, deadline);
        pool.removeLiquidity(minted, 0, 0, deadline);
        vm.stopPrank();
        assertLe(trader.balance, ethIn);
        assertLe(t.balanceOf(trader), tokensNeeded);
    }
}

contract ExchangeFuzz18DecimalsTest is ExchangeFuzz {
    function _decimals() internal pure override returns (uint8) {
        return 18;
    }
}

contract ExchangeFuzz6DecimalsTest is ExchangeFuzz {
    function _decimals() internal pure override returns (uint8) {
        return 6;
    }
}
