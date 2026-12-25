// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {IERC20Errors} from "@openzeppelin/contracts/interfaces/draft-IERC6093.sol";
import {IExchange} from "../../src/interfaces/IExchange.sol";
import {Base} from "../Base.t.sol";

contract LiquidityTest is Base {
    // ----------------------------------------------------------- first deposit

    function test_FirstDeposit_MintsEthAmountMinusLockedLiquidity() public {
        _fund(lp, exchange, 10 ether, 1000 ether);
        vm.prank(lp);
        uint256 minted = exchange.addLiquidity{value: 10 ether}(0, 1000 ether, deadline);

        assertEq(minted, 10 ether - MIN_LIQUIDITY);
        assertEq(exchange.balanceOf(lp), 10 ether - MIN_LIQUIDITY);
        assertEq(exchange.balanceOf(DEAD), MIN_LIQUIDITY);
        assertEq(exchange.totalSupply(), 10 ether);
    }

    function test_FirstDeposit_TakesAllOfferedAssets() public {
        _seed(exchange, 10 ether, 1000 ether);

        assertEq(address(exchange).balance, 10 ether);
        assertEq(token.balanceOf(address(exchange)), 1000 ether);
        assertEq(lp.balance, 0);
        assertEq(token.balanceOf(lp), 0);
    }

    function test_FirstDeposit_EmitsAddLiquidity() public {
        _fund(lp, exchange, 10 ether, 1000 ether);
        vm.expectEmit(address(exchange));
        emit IExchange.AddLiquidity(lp, 10 ether, 1000 ether);
        vm.prank(lp);
        exchange.addLiquidity{value: 10 ether}(0, 1000 ether, deadline);
    }

    function test_RevertWhen_FirstDepositOnlyCoversLockedLiquidity() public {
        _fund(lp, exchange, 1 ether, 1 ether);
        vm.prank(lp);
        vm.expectRevert(IExchange.InsufficientLiquidityMinted.selector);
        exchange.addLiquidity{value: MIN_LIQUIDITY}(0, 1 ether, deadline);
    }

    function test_RevertWhen_FirstDepositMintsLessThanMinimum() public {
        _fund(lp, exchange, 10 ether, 1000 ether);
        vm.prank(lp);
        vm.expectRevert(IExchange.InsufficientLiquidityMinted.selector);
        exchange.addLiquidity{value: 10 ether}(10 ether - MIN_LIQUIDITY + 1, 1000 ether, deadline);
    }

    // ----------------------------------------------------------- later deposits

    function test_LaterDeposit_FollowsPoolRatio() public {
        _seed(exchange, 10 ether, 1000 ether);
        _fund(trader, exchange, 1 ether, 500 ether);

        vm.prank(trader);
        uint256 minted = exchange.addLiquidity{value: 1 ether}(1 ether, 500 ether, deadline);

        assertEq(minted, 1 ether);
        assertEq(exchange.balanceOf(trader), 1 ether);
        // 1 ETH at 100 tokens per ETH, plus the rounding unit. The rest stays with the depositor.
        assertEq(token.balanceOf(trader), 400 ether - 1);
        assertEq(token.balanceOf(address(exchange)), 1100 ether + 1);
        assertEq(address(exchange).balance, 11 ether);
    }

    function test_LaterDeposit_AcceptsExactTokenLimit() public {
        _seed(exchange, 10 ether, 1000 ether);
        _fund(trader, exchange, 1 ether, 100 ether + 1);
        vm.prank(trader);
        exchange.addLiquidity{value: 1 ether}(0, 100 ether + 1, deadline);
        assertEq(token.balanceOf(trader), 0);
    }

    function test_RevertWhen_LaterDepositNeedsMoreThanMaxTokens() public {
        _seed(exchange, 10 ether, 1000 ether);
        _fund(trader, exchange, 1 ether, 500 ether);
        vm.prank(trader);
        vm.expectRevert(IExchange.ExcessiveInput.selector);
        exchange.addLiquidity{value: 1 ether}(0, 100 ether, deadline);
    }

    function test_RevertWhen_LaterDepositMintsLessThanMinimum() public {
        _seed(exchange, 10 ether, 1000 ether);
        _fund(trader, exchange, 1 ether, 500 ether);
        vm.prank(trader);
        vm.expectRevert(IExchange.InsufficientLiquidityMinted.selector);
        exchange.addLiquidity{value: 1 ether}(1 ether + 1, 500 ether, deadline);
    }

    function test_RevertWhen_LaterDepositRoundsToZeroLiquidity() public {
        _seed(exchange, 10 ether, 1000 ether);
        // Fees make each LP token worth more than 1 wei, so a 1 wei deposit is worth none.
        vm.deal(address(exchange), 20 ether);
        _fund(trader, exchange, 1, 1 ether);
        vm.prank(trader);
        vm.expectRevert(IExchange.InsufficientLiquidityMinted.selector);
        exchange.addLiquidity{value: 1}(0, 1 ether, deadline);
    }

    function test_RevertWhen_DepositingZero() public {
        _fund(lp, exchange, 1 ether, 1 ether);
        vm.startPrank(lp);
        vm.expectRevert(IExchange.ZeroAmount.selector);
        exchange.addLiquidity{value: 0}(0, 1 ether, deadline);
        vm.expectRevert(IExchange.ZeroAmount.selector);
        exchange.addLiquidity{value: 1 ether}(0, 0, deadline);
        vm.stopPrank();
    }

    function test_RevertWhen_DepositIsLate() public {
        _fund(lp, exchange, 1 ether, 1 ether);
        vm.warp(deadline + 1);
        vm.prank(lp);
        vm.expectRevert(IExchange.Expired.selector);
        exchange.addLiquidity{value: 1 ether}(0, 1 ether, deadline);
    }

    // -------------------------------------------------------------- withdrawals

    function test_Withdraw_PaysProportionalShare() public {
        _seed(exchange, 10 ether, 1000 ether);

        vm.expectEmit(address(exchange));
        emit IExchange.RemoveLiquidity(lp, 4 ether, 400 ether);
        vm.prank(lp);
        (uint256 ethAmount, uint256 tokenAmount) = exchange.removeLiquidity(4 ether, 4 ether, 400 ether, deadline);

        assertEq(ethAmount, 4 ether);
        assertEq(tokenAmount, 400 ether);
        assertEq(lp.balance, 4 ether);
        assertEq(token.balanceOf(lp), 400 ether);
        assertEq(exchange.balanceOf(lp), 6 ether - MIN_LIQUIDITY);
        assertEq(exchange.totalSupply(), 6 ether);
    }

    function test_Withdraw_WorksForTransferredLpTokens() public {
        _seed(exchange, 10 ether, 1000 ether);
        vm.prank(lp);
        assertTrue(exchange.transfer(recipient, 5 ether));

        vm.prank(recipient);
        exchange.removeLiquidity(5 ether, 5 ether, 500 ether, deadline);
        assertEq(recipient.balance, 5 ether);
        assertEq(token.balanceOf(recipient), 500 ether);
    }

    function test_Withdraw_ByEveryoneLeavesThePoolOpenForDeposits() public {
        _seed(exchange, 10 ether, 1000 ether);
        uint256 all = exchange.balanceOf(lp);
        vm.prank(lp);
        exchange.removeLiquidity(all, 0, 0, deadline);

        // Only the share behind the locked LP tokens is left.
        assertEq(exchange.totalSupply(), MIN_LIQUIDITY);
        assertEq(address(exchange).balance, MIN_LIQUIDITY);
        assertEq(token.balanceOf(address(exchange)), 100 * MIN_LIQUIDITY);

        _fund(trader, exchange, 2 ether, 200 ether + 1);
        vm.prank(trader);
        uint256 minted = exchange.addLiquidity{value: 2 ether}(0, 200 ether + 1, deadline);
        assertEq(minted, 2 ether);
    }

    function test_RevertWhen_WithdrawalIsBelowEitherMinimum() public {
        _seed(exchange, 10 ether, 1000 ether);
        vm.startPrank(lp);
        vm.expectRevert(IExchange.InsufficientOutput.selector);
        exchange.removeLiquidity(4 ether, 4 ether + 1, 0, deadline);
        vm.expectRevert(IExchange.InsufficientOutput.selector);
        exchange.removeLiquidity(4 ether, 0, 400 ether + 1, deadline);
        vm.stopPrank();
    }

    function test_RevertWhen_WithdrawingMoreThanHeld() public {
        _seed(exchange, 10 ether, 1000 ether);
        uint256 held = exchange.balanceOf(lp);
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, lp, held, held + 1));
        vm.prank(lp);
        exchange.removeLiquidity(held + 1, 0, 0, deadline);
    }

    function test_RevertWhen_WithdrawingFromEmptyPool() public {
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, lp, 0, 1));
        vm.prank(lp);
        exchange.removeLiquidity(1, 0, 0, deadline);
    }

    function test_RevertWhen_WithdrawingZero() public {
        _seed(exchange, 10 ether, 1000 ether);
        vm.prank(lp);
        vm.expectRevert(IExchange.ZeroAmount.selector);
        exchange.removeLiquidity(0, 0, 0, deadline);
    }

    function test_RevertWhen_WithdrawalIsLate() public {
        _seed(exchange, 10 ether, 1000 ether);
        vm.warp(deadline + 1);
        vm.prank(lp);
        vm.expectRevert(IExchange.Expired.selector);
        exchange.removeLiquidity(1 ether, 0, 0, deadline);
    }
}
