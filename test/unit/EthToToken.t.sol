// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {IExchange} from "../../src/interfaces/IExchange.sol";
import {Pricing} from "../../src/libraries/Pricing.sol";
import {MockERC20} from "../mocks/MockERC20.sol";
import {Base} from "../Base.t.sol";

contract EthToTokenTest is Base {
    /// @dev Selling 1 ETH into 10 ETH / 1000 tokens with a 1% fee: about 90.08 tokens.
    uint256 internal constant TOKENS_FOR_1_ETH =
        (uint256(1 ether) * 99 * 1000 ether) / (uint256(10 ether) * 100 + uint256(1 ether) * 99);
    /// @dev Buying 100 tokens from the same pool: about 1.122 ETH.
    uint256 internal constant ETH_FOR_100_TOKENS = (uint256(100 ether) * 10 ether * 100) / (uint256(900 ether) * 99) + 1;

    function setUp() public override {
        super.setUp();
        _seed(exchange, 10 ether, 1000 ether);
        vm.deal(trader, 5 ether);
    }

    // ------------------------------------------------------------- exact input

    function test_SwapInput_PaysTheConstantProductAmount() public {
        vm.expectEmit(address(exchange));
        emit IExchange.TokenPurchase(trader, 1 ether, TOKENS_FOR_1_ETH);
        vm.prank(trader);
        uint256 bought = exchange.ethToTokenSwapInput{value: 1 ether}(TOKENS_FOR_1_ETH, deadline);

        assertApproxEqAbs(TOKENS_FOR_1_ETH, 90.08 ether, 0.01 ether);
        assertEq(bought, TOKENS_FOR_1_ETH);
        assertEq(token.balanceOf(trader), TOKENS_FOR_1_ETH);
        assertEq(token.balanceOf(address(exchange)), 1000 ether - TOKENS_FOR_1_ETH);
        assertEq(address(exchange).balance, 11 ether);
    }

    function test_TransferInput_PaysTheRecipient() public {
        vm.prank(trader);
        exchange.ethToTokenTransferInput{value: 1 ether}(0, deadline, recipient);
        assertEq(token.balanceOf(recipient), TOKENS_FOR_1_ETH);
        assertEq(token.balanceOf(trader), 0);
    }

    function test_RevertWhen_InputBuysLessThanMinimum() public {
        vm.prank(trader);
        vm.expectRevert(IExchange.InsufficientOutput.selector);
        exchange.ethToTokenSwapInput{value: 1 ether}(TOKENS_FOR_1_ETH + 1, deadline);
    }

    function test_RevertWhen_InputIsTooSmallToBuyAnything() public {
        // At 10 ETH per token, 1 wei is worth less than one token unit.
        vm.deal(address(exchange), 10_000 ether);
        vm.prank(trader);
        vm.expectRevert(IExchange.InsufficientOutput.selector);
        exchange.ethToTokenSwapInput{value: 1}(0, deadline);
    }

    function test_RevertWhen_NoEthIsAttached() public {
        vm.prank(trader);
        vm.expectRevert(IExchange.ZeroAmount.selector);
        exchange.ethToTokenSwapInput(0, deadline);
    }

    // ------------------------------------------------------------ exact output

    function test_SwapOutput_BuysTheExactAmountAndRefundsTheRest() public {
        vm.expectEmit(address(exchange));
        emit IExchange.TokenPurchase(trader, ETH_FOR_100_TOKENS, 100 ether);
        vm.prank(trader);
        uint256 sold = exchange.ethToTokenSwapOutput{value: 5 ether}(100 ether, deadline);

        assertEq(sold, ETH_FOR_100_TOKENS);
        assertEq(token.balanceOf(trader), 100 ether);
        assertEq(trader.balance, 5 ether - ETH_FOR_100_TOKENS);
        assertEq(address(exchange).balance, 10 ether + ETH_FOR_100_TOKENS);
    }

    function test_TransferOutput_PaysTheRecipientButRefundsTheCaller() public {
        vm.prank(trader);
        exchange.ethToTokenTransferOutput{value: 5 ether}(100 ether, deadline, recipient);
        assertEq(token.balanceOf(recipient), 100 ether);
        assertEq(recipient.balance, 0);
        assertEq(trader.balance, 5 ether - ETH_FOR_100_TOKENS);
    }

    function test_SwapOutput_AcceptsTheExactPrice() public {
        vm.prank(trader);
        exchange.ethToTokenSwapOutput{value: ETH_FOR_100_TOKENS}(100 ether, deadline);
        assertEq(trader.balance, 5 ether - ETH_FOR_100_TOKENS);
    }

    function test_RevertWhen_AttachedEthIsBelowThePrice() public {
        vm.prank(trader);
        vm.expectRevert(IExchange.ExcessiveInput.selector);
        exchange.ethToTokenSwapOutput{value: ETH_FOR_100_TOKENS - 1}(100 ether, deadline);
    }

    function test_RevertWhen_BuyingZeroTokens() public {
        vm.prank(trader);
        vm.expectRevert(IExchange.ZeroAmount.selector);
        exchange.ethToTokenSwapOutput{value: 1 ether}(0, deadline);
    }

    function test_RevertWhen_BuyingTheWholeTokenReserve() public {
        vm.prank(trader);
        vm.expectRevert(Pricing.InsufficientReserve.selector);
        exchange.ethToTokenSwapOutput{value: 5 ether}(1000 ether, deadline);
    }

    // ------------------------------------------------------------ shared rules

    function test_RevertWhen_Late() public {
        vm.warp(deadline + 1);
        vm.startPrank(trader);
        vm.expectRevert(IExchange.Expired.selector);
        exchange.ethToTokenSwapInput{value: 1 ether}(0, deadline);
        vm.expectRevert(IExchange.Expired.selector);
        exchange.ethToTokenSwapOutput{value: 5 ether}(100 ether, deadline);
        vm.stopPrank();
    }

    function test_RevertWhen_RecipientIsInvalid() public {
        address[2] memory bad = [address(0), address(exchange)];
        vm.startPrank(trader);
        for (uint256 i; i < bad.length; ++i) {
            vm.expectRevert(IExchange.InvalidRecipient.selector);
            exchange.ethToTokenTransferInput{value: 1 ether}(0, deadline, bad[i]);
            vm.expectRevert(IExchange.InvalidRecipient.selector);
            exchange.ethToTokenTransferOutput{value: 5 ether}(100 ether, deadline, bad[i]);
        }
        vm.stopPrank();
    }

    function test_RevertWhen_PoolIsEmpty() public {
        IExchange empty = IExchange(factory.createExchange(address(new MockERC20("Token B", "TKB", 18))));
        vm.startPrank(trader);
        vm.expectRevert(Pricing.EmptyReserves.selector);
        empty.ethToTokenSwapInput{value: 1 ether}(0, deadline);
        vm.expectRevert(Pricing.EmptyReserves.selector);
        empty.ethToTokenSwapOutput{value: 1 ether}(1, deadline);
        vm.stopPrank();
    }

    function test_RevertWhen_EthIsSentWithoutACall() public {
        vm.prank(trader);
        (bool ok,) = address(exchange).call{value: 1 ether}("");
        assertFalse(ok);
        assertEq(trader.balance, 5 ether);
    }

    // ------------------------------------------------------------------ quotes

    function test_Quotes_MatchTheTrades() public view {
        assertEq(exchange.getEthToTokenInputPrice(1 ether), TOKENS_FOR_1_ETH);
        assertEq(exchange.getEthToTokenOutputPrice(100 ether), ETH_FOR_100_TOKENS);
    }

    function test_RevertWhen_QuotingZero() public {
        vm.expectRevert(IExchange.ZeroAmount.selector);
        exchange.getEthToTokenInputPrice(0);
        vm.expectRevert(IExchange.ZeroAmount.selector);
        exchange.getEthToTokenOutputPrice(0);
    }

    // -------------------------------------------------- effect on liquidity

    function test_Fees_IncreaseWhatLiquidityProvidersWithdraw() public {
        vm.prank(trader);
        exchange.ethToTokenSwapInput{value: 5 ether}(0, deadline);

        uint256 all = exchange.balanceOf(lp);
        vm.prank(lp);
        (uint256 ethOut, uint256 tokensOut) = exchange.removeLiquidity(all, 0, 0, deadline);
        // Without a fee, ETH x tokens would stay at 10 x 1000. The fee makes it grow.
        assertGt(ethOut * tokensOut, uint256(10 ether) * 1000 ether);
    }

    function test_Trading_StillWorksAfterEveryProviderLeaves() public {
        uint256 all = exchange.balanceOf(lp);
        vm.prank(lp);
        exchange.removeLiquidity(all, 0, 0, deadline);

        assertGt(exchange.getEthToTokenInputPrice(100), 0);
        vm.prank(trader);
        assertGt(exchange.ethToTokenSwapInput{value: 100}(1, deadline), 0);
    }
}
