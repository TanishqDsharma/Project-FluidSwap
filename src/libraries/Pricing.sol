// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

/// @title Pricing
/// @notice Constant-product (x * y = k) pricing with a 1% fee taken from the input.
/// @dev Both functions round in favour of the pool, so k never falls because of a trade.
library Pricing {
    /// @dev 99 / 100 of the input is priced; the other 1% stays in the pool for liquidity providers.
    uint256 internal constant FEE_NUMERATOR = 99;
    uint256 internal constant FEE_DENOMINATOR = 100;

    /// @notice One or both reserves are zero, so there is no price.
    error EmptyReserves();
    /// @notice The requested output is the whole reserve or more.
    error InsufficientReserve();

    /// @notice Output received for selling exactly `inputAmount`.
    /// @dev output = (input * 99 * outputReserve) / (inputReserve * 100 + input * 99), rounded down.
    function getInputPrice(uint256 inputAmount, uint256 inputReserve, uint256 outputReserve)
        internal
        pure
        returns (uint256 outputAmount)
    {
        if (inputReserve == 0 || outputReserve == 0) revert EmptyReserves();

        uint256 inputWithFee = inputAmount * FEE_NUMERATOR;
        outputAmount = (inputWithFee * outputReserve) / (inputReserve * FEE_DENOMINATOR + inputWithFee);
    }

    /// @notice Input needed to buy exactly `outputAmount`.
    /// @dev input = (output * inputReserve * 100) / ((outputReserve - output) * 99) + 1.
    /// The extra unit covers the division rounding down.
    function getOutputPrice(uint256 outputAmount, uint256 inputReserve, uint256 outputReserve)
        internal
        pure
        returns (uint256 inputAmount)
    {
        if (inputReserve == 0 || outputReserve == 0) revert EmptyReserves();
        if (outputAmount >= outputReserve) revert InsufficientReserve();

        uint256 numerator = outputAmount * inputReserve * FEE_DENOMINATOR;
        uint256 denominator = (outputReserve - outputAmount) * FEE_NUMERATOR;
        inputAmount = numerator / denominator + 1;
    }
}
