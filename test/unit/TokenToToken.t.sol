// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {Exchange} from "../../src/Exchange.sol";
import {IExchange} from "../../src/interfaces/IExchange.sol";
import {Pricing} from "../../src/libraries/Pricing.sol";
import {MockERC20} from "../mocks/MockERC20.sol";
import {Base} from "../Base.t.sol";

contract TokenToTokenTest is Base {
    MockERC20 internal tokenB;
    Exchange internal exchangeB;

    // Pool A holds 10 ETH / 1000 A, pool B holds 20 ETH / 500 B. Both charge 1%.

    /// @dev Selling 100 A gives about 0.9008 ETH, which buys about 21.35 B.
    uint256 internal constant ETH_FOR_100_A =
        (uint256(100 ether) * 99 * 10 ether) / (uint256(1000 ether) * 100 + uint256(100 ether) * 99);
    uint256 internal constant B_FOR_100_A =
        (ETH_FOR_100_A * 99 * 500 ether) / (uint256(20 ether) * 100 + ETH_FOR_100_A * 99);
    /// @dev Buying 20 B costs about 0.8418 ETH, which costs about 92.84 A.
    uint256 internal constant ETH_FOR_20_B = (uint256(20 ether) * 20 ether * 100) / (uint256(480 ether) * 99) + 1;
    uint256 internal constant A_FOR_20_B = (ETH_FOR_20_B * 1000 ether * 100) / ((10 ether - ETH_FOR_20_B) * 99) + 1;

    function setUp() public override {
        super.setUp();
        tokenB = new MockERC20("Token B", "TKB", 18);
        exchangeB = Exchange(factory.createExchange(address(tokenB)));
        _seed(exchange, 10 ether, 1000 ether);
        _seed(exchangeB, 20 ether, 500 ether);
        _fund(trader, exchange, 0, 200 ether);
    }

    // ------------------------------------------------------------- exact input

    function test_SwapInput_ChainsBothTrades() public {
        vm.expectEmit(address(exchangeB));
        emit IExchange.TokenPurchase(address(exchange), ETH_FOR_100_A, B_FOR_100_A);
        vm.expectEmit(address(exchange));
        emit IExchange.EthPurchase(trader, 100 ether, ETH_FOR_100_A);
        vm.prank(trader);
        uint256 bought =
            exchange.tokenToTokenSwapInput(100 ether, B_FOR_100_A, ETH_FOR_100_A, deadline, address(tokenB));

        assertApproxEqAbs(B_FOR_100_A, 21.35 ether, 0.01 ether);
        assertEq(bought, B_FOR_100_A);
        assertEq(tokenB.balanceOf(trader), B_FOR_100_A);
        assertEq(token.balanceOf(trader), 100 ether);
        // The ETH that leaves pool A is exactly what enters pool B.
        assertEq(address(exchange).balance, 10 ether - ETH_FOR_100_A);
        assertEq(address(exchangeB).balance, 20 ether + ETH_FOR_100_A);
    }

    function test_TransferInput_PaysTheRecipient() public {
        vm.prank(trader);
        exchange.tokenToTokenTransferInput(100 ether, 0, 0, deadline, recipient, address(tokenB));
        assertEq(tokenB.balanceOf(recipient), B_FOR_100_A);
        assertEq(tokenB.balanceOf(trader), 0);
    }

    function test_RevertWhen_InputBuysTooFewTokens() public {
        vm.prank(trader);
        vm.expectRevert(IExchange.InsufficientOutput.selector);
        exchange.tokenToTokenSwapInput(100 ether, B_FOR_100_A + 1, 0, deadline, address(tokenB));
    }

    function test_RevertWhen_InputBuysTooLittleEthOnTheWay() public {
        vm.prank(trader);
        vm.expectRevert(IExchange.InsufficientOutput.selector);
        exchange.tokenToTokenSwapInput(100 ether, 0, ETH_FOR_100_A + 1, deadline, address(tokenB));
    }

    function test_RevertWhen_InputIsTooSmallToBuyAnything() public {
        vm.prank(trader);
        vm.expectRevert(IExchange.InsufficientOutput.selector);
        exchange.tokenToTokenSwapInput(1, 0, 0, deadline, address(tokenB));
    }

    // ------------------------------------------------------------ exact output

    function test_SwapOutput_BuysTheExactAmount() public {
        vm.prank(trader);
        uint256 sold = exchange.tokenToTokenSwapOutput(20 ether, A_FOR_20_B, ETH_FOR_20_B, deadline, address(tokenB));

        assertApproxEqAbs(A_FOR_20_B, 92.84 ether, 0.01 ether);
        assertEq(sold, A_FOR_20_B);
        assertEq(tokenB.balanceOf(trader), 20 ether);
        assertEq(token.balanceOf(trader), 200 ether - A_FOR_20_B);
        assertEq(address(exchange).balance, 10 ether - ETH_FOR_20_B);
        assertEq(address(exchangeB).balance, 20 ether + ETH_FOR_20_B);
    }

    function test_TransferOutput_PaysTheRecipient() public {
        vm.prank(trader);
        exchange.tokenToTokenTransferOutput(
            20 ether, type(uint256).max, type(uint256).max, deadline, recipient, address(tokenB)
        );
        assertEq(tokenB.balanceOf(recipient), 20 ether);
    }

    function test_RevertWhen_OutputCostsTooManyTokens() public {
        vm.prank(trader);
        vm.expectRevert(IExchange.ExcessiveInput.selector);
        exchange.tokenToTokenSwapOutput(20 ether, A_FOR_20_B - 1, type(uint256).max, deadline, address(tokenB));
    }

    function test_RevertWhen_OutputCostsTooMuchEthOnTheWay() public {
        vm.prank(trader);
        vm.expectRevert(IExchange.ExcessiveInput.selector);
        exchange.tokenToTokenSwapOutput(20 ether, type(uint256).max, ETH_FOR_20_B - 1, deadline, address(tokenB));
    }

    function test_RevertWhen_OutputNeedsMoreEthThanTheFirstPoolHolds() public {
        // 200 B costs about 13.5 ETH, but pool A only holds 10.
        vm.prank(trader);
        vm.expectRevert(Pricing.InsufficientReserve.selector);
        exchange.tokenToTokenSwapOutput(200 ether, type(uint256).max, type(uint256).max, deadline, address(tokenB));
    }

    // ------------------------------------------------------------ shared rules

    function test_RevertWhen_TargetIsTheSameToken() public {
        _expectInvalidExchange(address(token));
    }

    function test_RevertWhen_TargetHasNoExchange() public {
        _expectInvalidExchange(makeAddr("unknown token"));
    }

    function test_RevertWhen_TargetExchangeIsEmpty() public {
        MockERC20 tokenC = new MockERC20("Token C", "TKC", 18);
        factory.createExchange(address(tokenC));
        vm.prank(trader);
        vm.expectRevert(Pricing.EmptyReserves.selector);
        exchange.tokenToTokenSwapInput(100 ether, 0, 0, deadline, address(tokenC));
    }

    function test_RevertWhen_AmountIsZero() public {
        vm.startPrank(trader);
        vm.expectRevert(IExchange.ZeroAmount.selector);
        exchange.tokenToTokenSwapInput(0, 0, 0, deadline, address(tokenB));
        vm.expectRevert(IExchange.ZeroAmount.selector);
        exchange.tokenToTokenSwapOutput(0, 200 ether, 1 ether, deadline, address(tokenB));
        vm.stopPrank();
    }

    function test_RevertWhen_Late() public {
        vm.warp(deadline + 1);
        vm.startPrank(trader);
        vm.expectRevert(IExchange.Expired.selector);
        exchange.tokenToTokenSwapInput(100 ether, 0, 0, deadline, address(tokenB));
        vm.expectRevert(IExchange.Expired.selector);
        exchange.tokenToTokenSwapOutput(20 ether, 200 ether, 1 ether, deadline, address(tokenB));
        vm.stopPrank();
    }

    function test_RevertWhen_RecipientIsInvalid() public {
        // Tokens sent to either exchange would be lost to the sender.
        address[3] memory bad = [address(0), address(exchange), address(exchangeB)];
        vm.startPrank(trader);
        for (uint256 i; i < bad.length; ++i) {
            vm.expectRevert(IExchange.InvalidRecipient.selector);
            exchange.tokenToTokenTransferInput(100 ether, 0, 0, deadline, bad[i], address(tokenB));
            vm.expectRevert(IExchange.InvalidRecipient.selector);
            exchange.tokenToTokenTransferOutput(20 ether, 200 ether, 1 ether, deadline, bad[i], address(tokenB));
        }
        vm.stopPrank();
    }

    function _expectInvalidExchange(address tokenOut) private {
        vm.startPrank(trader);
        vm.expectRevert(IExchange.InvalidExchange.selector);
        exchange.tokenToTokenSwapInput(100 ether, 0, 0, deadline, tokenOut);
        vm.expectRevert(IExchange.InvalidExchange.selector);
        exchange.tokenToTokenSwapOutput(20 ether, 200 ether, 1 ether, deadline, tokenOut);
        vm.stopPrank();
    }
}
