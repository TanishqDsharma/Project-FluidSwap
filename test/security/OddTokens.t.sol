// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Exchange} from "../../src/Exchange.sol";
import {IExchange} from "../../src/interfaces/IExchange.sol";
import {FalseReturnToken, FeeToken, NoReturnToken} from "../mocks/OddTokens.sol";
import {Base} from "../Base.t.sol";

contract OddTokensTest is Base {
    function test_NoReturnToken_WorksEndToEnd() public {
        NoReturnToken odd = new NoReturnToken();
        Exchange pool = Exchange(factory.createExchange(address(odd)));
        odd.mint(lp, 1100 ether);
        vm.deal(lp, 11 ether);

        vm.startPrank(lp);
        odd.approve(address(pool), type(uint256).max);
        pool.addLiquidity{value: 10 ether}(0, 1000 ether, deadline);
        uint256 bought = pool.ethToTokenSwapInput{value: 1 ether}(1, deadline);
        assertEq(odd.balanceOf(lp), 100 ether + bought);
        assertGt(pool.tokenToEthSwapInput(bought, 1, deadline), 0);
        (, uint256 tokensOut) = pool.removeLiquidity(5 ether, 1, 1, deadline);
        vm.stopPrank();
        assertEq(odd.balanceOf(lp), 100 ether + tokensOut);
    }

    function test_RevertWhen_TokenReturnsFalse() public {
        FalseReturnToken odd = new FalseReturnToken();
        Exchange pool = Exchange(factory.createExchange(address(odd)));
        vm.deal(lp, 10 ether);
        vm.prank(lp);
        vm.expectRevert(abi.encodeWithSelector(SafeERC20.SafeERC20FailedOperation.selector, address(odd)));
        pool.addLiquidity{value: 10 ether}(0, 1000 ether, deadline);
    }

    function test_RevertWhen_DepositingATransferFeeToken() public {
        (FeeToken fee, Exchange pool) = _feePool();
        fee.setFeePercent(1);
        _fund(trader, pool, 1 ether, 500 ether);
        vm.prank(trader);
        vm.expectRevert(IExchange.UnsupportedToken.selector);
        pool.addLiquidity{value: 1 ether}(0, 500 ether, deadline);
    }

    function test_RevertWhen_SellingATransferFeeToken() public {
        (FeeToken fee, Exchange pool) = _feePool();
        fee.setFeePercent(1);
        _fund(trader, pool, 0, 500 ether);
        vm.startPrank(trader);
        vm.expectRevert(IExchange.UnsupportedToken.selector);
        pool.tokenToEthSwapInput(1 ether, 0, deadline);
        vm.expectRevert(IExchange.UnsupportedToken.selector);
        pool.tokenToEthSwapOutput(0.1 ether, 500 ether, deadline);
        vm.stopPrank();
    }

    function test_FeeSwitchedOnLater_StillLetsProvidersWithdraw() public {
        (FeeToken fee, Exchange pool) = _feePool();
        fee.setFeePercent(1);
        uint256 all = pool.balanceOf(lp);
        vm.prank(lp);
        (uint256 ethAmount, uint256 tokenAmount) = pool.removeLiquidity(all, 0, 0, deadline);
        assertEq(lp.balance, ethAmount);
        assertEq(fee.balanceOf(lp), tokenAmount - tokenAmount / 100);
    }

    function _feePool() private returns (FeeToken fee, Exchange pool) {
        fee = new FeeToken();
        pool = Exchange(factory.createExchange(address(fee)));
        _seed(pool, 10 ether, 1000 ether);
    }
}
