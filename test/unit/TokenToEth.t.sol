// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {IERC20Errors} from "@openzeppelin/contracts/interfaces/draft-IERC6093.sol";
import {Errors} from "@openzeppelin/contracts/utils/Errors.sol";
import {IExchange} from "../../src/interfaces/IExchange.sol";
import {Pricing} from "../../src/libraries/Pricing.sol";
import {MockERC20} from "../mocks/MockERC20.sol";
import {Base} from "../Base.t.sol";

/// Has no way to receive ETH.
contract RejectsEther {}

contract TokenToEthTest is Base {
    /// @dev Selling 100 tokens into 10 ETH / 1000 tokens with a 1% fee: about 0.9008 ETH.
    uint256 internal constant ETH_FOR_100_TOKENS =
        (uint256(100 ether) * 99 * 10 ether) / (uint256(1000 ether) * 100 + uint256(100 ether) * 99);
    /// @dev Buying 1 ETH from the same pool: about 112.23 tokens.
    uint256 internal constant TOKENS_FOR_1_ETH = (uint256(1 ether) * 1000 ether * 100) / (uint256(9 ether) * 99) + 1;

    function setUp() public override {
        super.setUp();
        _seed(exchange, 10 ether, 1000 ether);
        _fund(trader, exchange, 0, 200 ether);
    }

    // ------------------------------------------------------------- exact input

    function test_SwapInput_PaysTheConstantProductAmount() public {
        vm.expectEmit(address(exchange));
        emit IExchange.EthPurchase(trader, 100 ether, ETH_FOR_100_TOKENS);
        vm.prank(trader);
        uint256 bought = exchange.tokenToEthSwapInput(100 ether, ETH_FOR_100_TOKENS, deadline);

        assertApproxEqAbs(ETH_FOR_100_TOKENS, 0.9008 ether, 0.0001 ether);
        assertEq(bought, ETH_FOR_100_TOKENS);
        assertEq(trader.balance, ETH_FOR_100_TOKENS);
        assertEq(token.balanceOf(trader), 100 ether);
        assertEq(address(exchange).balance, 10 ether - ETH_FOR_100_TOKENS);
        assertEq(token.balanceOf(address(exchange)), 1100 ether);
    }

    function test_TransferInput_PaysTheRecipient() public {
        vm.prank(trader);
        exchange.tokenToEthTransferInput(100 ether, 0, deadline, recipient);
        assertEq(recipient.balance, ETH_FOR_100_TOKENS);
        assertEq(trader.balance, 0);
    }

    function test_RevertWhen_InputBuysLessThanMinimum() public {
        vm.prank(trader);
        vm.expectRevert(IExchange.InsufficientOutput.selector);
        exchange.tokenToEthSwapInput(100 ether, ETH_FOR_100_TOKENS + 1, deadline);
    }

    function test_RevertWhen_InputIsTooSmallToBuyAnything() public {
        // At 100 tokens per ETH, one token unit is worth less than 1 wei.
        vm.prank(trader);
        vm.expectRevert(IExchange.InsufficientOutput.selector);
        exchange.tokenToEthSwapInput(1, 0, deadline);
        assertEq(token.balanceOf(trader), 200 ether);
    }

    // ------------------------------------------------------------ exact output

    function test_SwapOutput_BuysTheExactAmount() public {
        vm.expectEmit(address(exchange));
        emit IExchange.EthPurchase(trader, TOKENS_FOR_1_ETH, 1 ether);
        vm.prank(trader);
        uint256 sold = exchange.tokenToEthSwapOutput(1 ether, TOKENS_FOR_1_ETH, deadline);

        assertApproxEqAbs(TOKENS_FOR_1_ETH, 112.23 ether, 0.01 ether);
        assertEq(sold, TOKENS_FOR_1_ETH);
        assertEq(trader.balance, 1 ether);
        assertEq(token.balanceOf(trader), 200 ether - TOKENS_FOR_1_ETH);
    }

    function test_TransferOutput_PaysTheRecipient() public {
        vm.prank(trader);
        exchange.tokenToEthTransferOutput(1 ether, 200 ether, deadline, recipient);
        assertEq(recipient.balance, 1 ether);
        assertEq(token.balanceOf(trader), 200 ether - TOKENS_FOR_1_ETH);
    }

    function test_RevertWhen_PriceIsAboveMaxTokens() public {
        vm.prank(trader);
        vm.expectRevert(IExchange.ExcessiveInput.selector);
        exchange.tokenToEthSwapOutput(1 ether, TOKENS_FOR_1_ETH - 1, deadline);
    }

    function test_RevertWhen_BuyingTheWholeEthReserve() public {
        vm.prank(trader);
        vm.expectRevert(Pricing.InsufficientReserve.selector);
        exchange.tokenToEthSwapOutput(10 ether, type(uint256).max, deadline);
    }

    // ------------------------------------------------------------ shared rules

    function test_RevertWhen_AmountIsZero() public {
        vm.startPrank(trader);
        vm.expectRevert(IExchange.ZeroAmount.selector);
        exchange.tokenToEthSwapInput(0, 0, deadline);
        vm.expectRevert(IExchange.ZeroAmount.selector);
        exchange.tokenToEthSwapOutput(0, 200 ether, deadline);
        vm.stopPrank();
    }

    function test_RevertWhen_Late() public {
        vm.warp(deadline + 1);
        vm.startPrank(trader);
        vm.expectRevert(IExchange.Expired.selector);
        exchange.tokenToEthSwapInput(100 ether, 0, deadline);
        vm.expectRevert(IExchange.Expired.selector);
        exchange.tokenToEthSwapOutput(1 ether, 200 ether, deadline);
        vm.stopPrank();
    }

    function test_RevertWhen_RecipientIsInvalid() public {
        address[2] memory bad = [address(0), address(exchange)];
        vm.startPrank(trader);
        for (uint256 i; i < bad.length; ++i) {
            vm.expectRevert(IExchange.InvalidRecipient.selector);
            exchange.tokenToEthTransferInput(100 ether, 0, deadline, bad[i]);
            vm.expectRevert(IExchange.InvalidRecipient.selector);
            exchange.tokenToEthTransferOutput(1 ether, 200 ether, deadline, bad[i]);
        }
        vm.stopPrank();
    }

    function test_RevertWhen_RecipientCannotReceiveEth() public {
        address rejects = address(new RejectsEther());
        vm.startPrank(trader);
        vm.expectRevert(Errors.FailedCall.selector);
        exchange.tokenToEthTransferInput(100 ether, 0, deadline, rejects);
        vm.expectRevert(Errors.FailedCall.selector);
        exchange.tokenToEthTransferOutput(1 ether, 200 ether, deadline, rejects);
        vm.stopPrank();
        assertEq(token.balanceOf(trader), 200 ether);
    }

    function test_RevertWhen_AllowanceIsTooLow() public {
        vm.startPrank(trader);
        token.approve(address(exchange), 99 ether);
        vm.expectRevert(
            abi.encodeWithSelector(
                IERC20Errors.ERC20InsufficientAllowance.selector, address(exchange), 99 ether, 100 ether
            )
        );
        exchange.tokenToEthSwapInput(100 ether, 0, deadline);
        vm.stopPrank();
    }

    function test_RevertWhen_PoolIsEmpty() public {
        IExchange empty = IExchange(factory.createExchange(address(new MockERC20("Token B", "TKB", 18))));
        vm.startPrank(trader);
        vm.expectRevert(Pricing.EmptyReserves.selector);
        empty.tokenToEthSwapInput(1 ether, 0, deadline);
        vm.expectRevert(Pricing.EmptyReserves.selector);
        empty.tokenToEthSwapOutput(1, 1 ether, deadline);
        vm.stopPrank();
    }

    // ------------------------------------------------------------------ quotes

    function test_Quotes_MatchTheTrades() public view {
        assertEq(exchange.getTokenToEthInputPrice(100 ether), ETH_FOR_100_TOKENS);
        assertEq(exchange.getTokenToEthOutputPrice(1 ether), TOKENS_FOR_1_ETH);
    }

    function test_RevertWhen_QuotingZero() public {
        vm.expectRevert(IExchange.ZeroAmount.selector);
        exchange.getTokenToEthInputPrice(0);
        vm.expectRevert(IExchange.ZeroAmount.selector);
        exchange.getTokenToEthOutputPrice(0);
    }
}
