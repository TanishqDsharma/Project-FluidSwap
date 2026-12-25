// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {Errors} from "@openzeppelin/contracts/utils/Errors.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Exchange} from "../../src/Exchange.sol";
import {IExchange} from "../../src/interfaces/IExchange.sol";
import {HookToken, ITokenHook} from "../mocks/OddTokens.sol";
import {Base} from "../Base.t.sol";

/// @notice Runs one call, and makes a second call from inside it when it gets control.
contract Reenterer is ITokenHook {
    address private _target;
    bytes private _payload;
    bool private _armed;

    bool public attempted;
    bool public succeeded;
    bytes public result;

    function arm(address target, bytes calldata payload) external {
        (_target, _payload, _armed) = (target, payload, true);
        (attempted, succeeded, result) = (false, false, "");
    }

    function execute(address target, uint256 value, bytes calldata data) external returns (bytes memory) {
        (bool ok, bytes memory returned) = target.call{value: value}(data);
        if (!ok) {
            assembly {
                revert(add(returned, 32), mload(returned))
            }
        }
        return returned;
    }

    function onTokensLeaving() external {
        _reenter();
    }

    receive() external payable {
        _reenter();
    }

    function _reenter() private {
        if (!_armed) return;
        _armed = false;
        attempted = true;
        (succeeded, result) = _target.call(_payload);
    }
}

contract AttacksTest is Base {
    HookToken internal hookToken;
    Exchange internal hookExchange;
    Reenterer internal attacker;

    function setUp() public override {
        super.setUp();
        hookToken = new HookToken();
        hookExchange = Exchange(factory.createExchange(address(hookToken)));
        _seed(hookExchange, 10 ether, 1000 ether);
        _seed(exchange, 10 ether, 1000 ether);

        attacker = new Reenterer();
        vm.deal(address(attacker), 10 ether);
        hookToken.mint(address(attacker), 1000 ether);
        vm.startPrank(address(attacker));
        hookToken.register();
        hookToken.approve(address(hookExchange), type(uint256).max);
        vm.stopPrank();
    }

    // -------------------------------------------------------------- reentrancy

    function test_Reentrancy_IsBlockedFromATokenCallback() public {
        bytes[] memory payloads = _everyLockedCall();
        for (uint256 i; i < payloads.length; ++i) {
            attacker.arm(address(hookExchange), payloads[i]);
            attacker.execute(
                address(hookExchange), 0, abi.encodeCall(IExchange.tokenToEthSwapInput, (1 ether, 0, deadline))
            );
            _assertReentryBlocked();
        }
    }

    function test_Reentrancy_IsBlockedFromAnEthPayout() public {
        vm.prank(lp);
        assertTrue(hookExchange.transfer(address(attacker), 5 ether));

        bytes[] memory payloads = _everyLockedCall();
        for (uint256 i; i < payloads.length; ++i) {
            attacker.arm(address(hookExchange), payloads[i]);
            attacker.execute(
                address(hookExchange), 0, abi.encodeCall(IExchange.removeLiquidity, (0.1 ether, 0, 0, deadline))
            );
            _assertReentryBlocked();
        }
    }

    function test_Reentrancy_IsBlockedFromAnEthRefund() public {
        attacker.arm(address(hookExchange), abi.encodeCall(IExchange.tokenToEthSwapInput, (1 ether, 0, deadline)));
        attacker.execute(
            address(hookExchange), 5 ether, abi.encodeCall(IExchange.ethToTokenSwapOutput, (1 ether, deadline))
        );
        _assertReentryBlocked();
    }

    /// The caller moves the second pool's price after it was quoted. ETH must not get stuck between the pools.
    function test_TokenToToken_RevertsIfTheTargetPriceMovesMidTrade() public {
        token.mint(address(attacker), 100 ether);
        vm.prank(address(attacker));
        token.approve(address(exchange), type(uint256).max);
        attacker.arm(address(exchange), abi.encodeCall(IExchange.tokenToEthSwapInput, (100 ether, 0, deadline)));

        vm.expectRevert(Errors.FailedCall.selector);
        attacker.execute(
            address(hookExchange),
            0,
            abi.encodeCall(
                IExchange.tokenToTokenSwapOutput,
                (10 ether, type(uint256).max, type(uint256).max, deadline, address(token))
            )
        );
        assertEq(address(hookExchange).balance, 10 ether);
        assertEq(address(exchange).balance, 10 ether);
    }

    // -------------------------------------------------------------- forced ETH

    function test_ForcedEth_DoesNotBlockTheFirstDeposit() public {
        HookToken fresh = new HookToken();
        Exchange pool = Exchange(factory.createExchange(address(fresh)));
        vm.deal(address(pool), 1 ether);

        _seed(pool, 2 ether, 100 ether);
        assertEq(pool.balanceOf(lp), 3 ether - MIN_LIQUIDITY);
        assertEq(pool.totalSupply(), address(pool).balance);
    }

    function test_ForcedEth_IsAGiftToLiquidityProviders() public {
        vm.deal(address(exchange), 15 ether);
        uint256 all = exchange.balanceOf(lp);
        vm.prank(lp);
        (uint256 ethAmount,) = exchange.removeLiquidity(all, 0, 0, deadline);
        assertApproxEqAbs(ethAmount, 15 ether, 1e6);
    }

    // --------------------------------------------------------- share inflation

    /// Attacker buys the smallest stake, then inflates its price to make the next deposit round down.
    function test_ShareInflation_CostsTheAttackerFarMoreThanTheVictim() public {
        Exchange pool = _inflatedPool(10 ether);

        _fund(trader, pool, 1 ether, 1000 ether);
        vm.startPrank(trader);
        uint256 minted = pool.addLiquidity{value: 1 ether}(0, 1000 ether, deadline);
        (uint256 victimEth,) = pool.removeLiquidity(minted, 0, 0, deadline);
        vm.stopPrank();
        uint256 victimLoss = 1 ether - victimEth;

        uint256 stake = pool.balanceOf(lp);
        vm.prank(lp);
        (uint256 attackerEth,) = pool.removeLiquidity(stake, 0, 0, deadline);
        uint256 attackerLoss = 10 ether + MIN_LIQUIDITY + 1 - attackerEth;

        assertGt(attackerLoss, 9.9 ether);
        assertLt(victimLoss, 0.02 ether);
    }

    function test_ShareInflation_IsStoppedByTheMinimumLiquidityLimit() public {
        Exchange pool = _inflatedPool(10 ether);
        _fund(trader, pool, 1 ether, 1000 ether);
        vm.prank(trader);
        vm.expectRevert(IExchange.InsufficientLiquidityMinted.selector);
        pool.addLiquidity{value: 1 ether}(0.99 ether, 1000 ether, deadline);
    }

    // ----------------------------------------------------------------- helpers

    function _inflatedPool(uint256 gift) private returns (Exchange pool) {
        pool = Exchange(factory.createExchange(address(new HookToken())));
        _seed(pool, MIN_LIQUIDITY + 1, MIN_LIQUIDITY + 1);
        assertEq(pool.balanceOf(lp), 1);
        vm.deal(address(pool), address(pool).balance + gift);
    }

    function _assertReentryBlocked() private view {
        assertTrue(attacker.attempted(), "attacker never got control");
        assertFalse(attacker.succeeded(), "re-entry succeeded");
        assertEq(bytes4(attacker.result()), ReentrancyGuard.ReentrancyGuardReentrantCall.selector);
    }

    /// @dev Every state-changing function and every quote.
    function _everyLockedCall() private view returns (bytes[] memory p) {
        address me = address(attacker);
        address out = address(token);
        uint256 max = type(uint256).max;
        p = new bytes[](18);
        p[0] = abi.encodeCall(IExchange.addLiquidity, (0, max, deadline));
        p[1] = abi.encodeCall(IExchange.removeLiquidity, (1, 0, 0, deadline));
        p[2] = abi.encodeCall(IExchange.ethToTokenSwapInput, (0, deadline));
        p[3] = abi.encodeCall(IExchange.ethToTokenTransferInput, (0, deadline, me));
        p[4] = abi.encodeCall(IExchange.ethToTokenSwapOutput, (1, deadline));
        p[5] = abi.encodeCall(IExchange.ethToTokenTransferOutput, (1, deadline, me));
        p[6] = abi.encodeCall(IExchange.tokenToEthSwapInput, (1 ether, 0, deadline));
        p[7] = abi.encodeCall(IExchange.tokenToEthTransferInput, (1 ether, 0, deadline, me));
        p[8] = abi.encodeCall(IExchange.tokenToEthSwapOutput, (1, max, deadline));
        p[9] = abi.encodeCall(IExchange.tokenToEthTransferOutput, (1, max, deadline, me));
        p[10] = abi.encodeCall(IExchange.tokenToTokenSwapInput, (1 ether, 0, 0, deadline, out));
        p[11] = abi.encodeCall(IExchange.tokenToTokenTransferInput, (1 ether, 0, 0, deadline, me, out));
        p[12] = abi.encodeCall(IExchange.tokenToTokenSwapOutput, (1, max, max, deadline, out));
        p[13] = abi.encodeCall(IExchange.tokenToTokenTransferOutput, (1, max, max, deadline, me, out));
        p[14] = abi.encodeCall(IExchange.getEthToTokenInputPrice, (1 ether));
        p[15] = abi.encodeCall(IExchange.getEthToTokenOutputPrice, (1 ether));
        p[16] = abi.encodeCall(IExchange.getTokenToEthInputPrice, (1 ether));
        p[17] = abi.encodeCall(IExchange.getTokenToEthOutputPrice, (1 ether));
    }
}
