// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {Test} from "forge-std/Test.sol";
import {Pricing} from "../../src/libraries/Pricing.sol";

/// Library calls are inlined, so reverts need an external call to be caught.
contract PricingHarness {
    function getInputPrice(uint256 inputAmount, uint256 inputReserve, uint256 outputReserve)
        external
        pure
        returns (uint256)
    {
        return Pricing.getInputPrice(inputAmount, inputReserve, outputReserve);
    }

    function getOutputPrice(uint256 outputAmount, uint256 inputReserve, uint256 outputReserve)
        external
        pure
        returns (uint256)
    {
        return Pricing.getOutputPrice(outputAmount, inputReserve, outputReserve);
    }
}

contract PricingTest is Test {
    PricingHarness internal pricing = new PricingHarness();

    function test_InputPrice_TakesOnePercentFeeAndRoundsDown() public view {
        // 100 * 99 * 1000 / (1000 * 100 + 100 * 99) = 90.08
        assertEq(pricing.getInputPrice(100, 1000, 1000), 90);
    }

    function test_InputPrice_UsesReservesInOrder() public view {
        // 10 * 99 * 5000 / (1000 * 100 + 10 * 99) = 49.01
        assertEq(pricing.getInputPrice(10, 1000, 5000), 49);
        // 10 * 99 * 1000 / (5000 * 100 + 10 * 99) = 1.97
        assertEq(pricing.getInputPrice(10, 5000, 1000), 1);
    }

    function test_OutputPrice_AddsFeeAndRoundsUp() public view {
        // 90 * 1000 * 100 / ((1000 - 90) * 99) = 99.9, plus 1
        assertEq(pricing.getOutputPrice(90, 1000, 1000), 100);
    }

    function test_InputPrice_CannotEmptyTheReserve() public view {
        assertLt(pricing.getInputPrice(1e30, 1000, 1000), 1000);
    }

    function test_RevertWhen_EitherReserveIsEmpty() public {
        vm.expectRevert(Pricing.EmptyReserves.selector);
        pricing.getInputPrice(1, 0, 1000);
        vm.expectRevert(Pricing.EmptyReserves.selector);
        pricing.getInputPrice(1, 1000, 0);
        vm.expectRevert(Pricing.EmptyReserves.selector);
        pricing.getOutputPrice(1, 0, 1000);
        vm.expectRevert(Pricing.EmptyReserves.selector);
        pricing.getOutputPrice(1, 1000, 0);
    }

    function test_RevertWhen_OutputIsWholeReserveOrMore() public {
        vm.expectRevert(Pricing.InsufficientReserve.selector);
        pricing.getOutputPrice(1000, 1000, 1000);
        vm.expectRevert(Pricing.InsufficientReserve.selector);
        pricing.getOutputPrice(1001, 1000, 1000);
    }
}
