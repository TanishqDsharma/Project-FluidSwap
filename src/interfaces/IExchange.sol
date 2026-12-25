// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

/// @title IExchange
/// @notice One ETH/token pool. The exchange contract is also the pool's ERC-20 liquidity (LP) token.
/// @dev Naming follows Uniswap V1:
///      - "Input" functions fix what the caller sells, "Output" functions fix what the caller buys;
///      - "Swap" functions pay the caller, "Transfer" functions pay `recipient`.
///      A `deadline` is a unix timestamp; the call reverts once the block time is past it.
interface IExchange {
    event TokenPurchase(address indexed buyer, uint256 ethSold, uint256 tokensBought);
    event EthPurchase(address indexed buyer, uint256 tokensSold, uint256 ethBought);
    event AddLiquidity(address indexed provider, uint256 ethAmount, uint256 tokenAmount);
    event RemoveLiquidity(address indexed provider, uint256 ethAmount, uint256 tokenAmount);

    /// @notice The deadline has passed.
    error Expired();
    /// @notice An amount that must be positive is zero.
    error ZeroAmount();
    /// @notice The recipient is the zero address or the exchange itself.
    error InvalidRecipient();
    /// @notice The target token has no exchange, or is this exchange's own token.
    error InvalidExchange();
    /// @notice The caller would receive less than the minimum, or nothing at all.
    error InsufficientOutput();
    /// @notice The caller would pay more than the maximum.
    error ExcessiveInput();
    /// @notice The deposit is worth fewer LP tokens than the minimum, or none.
    error InsufficientLiquidityMinted();
    /// @notice The exchange did not receive the full amount, as with transfer-fee tokens.
    error UnsupportedToken();

    /// @notice LP tokens locked forever by the first deposit.
    function MINIMUM_LIQUIDITY() external view returns (uint256);
    /// @notice Token traded against ETH.
    function tokenAddress() external view returns (address);
    /// @notice Factory that deployed this exchange.
    function factoryAddress() external view returns (address);

    // ------------------------------------------------------------- liquidity

    /// @notice Deposits the attached ETH plus tokens at the pool's current ratio and mints LP tokens.
    /// @dev The first deposit sets the price: it takes exactly `maxTokens`.
    /// @param minLiquidity Fewest LP tokens to accept.
    /// @param maxTokens Most tokens to deposit.
    function addLiquidity(uint256 minLiquidity, uint256 maxTokens, uint256 deadline)
        external
        payable
        returns (uint256 liquidity);

    /// @notice Burns `amount` LP tokens for a proportional share of both reserves.
    function removeLiquidity(uint256 amount, uint256 minEth, uint256 minTokens, uint256 deadline)
        external
        returns (uint256 ethAmount, uint256 tokenAmount);

    // ---------------------------------------------------------- ETH to token

    /// @notice Sells all attached ETH for at least `minTokens`.
    function ethToTokenSwapInput(uint256 minTokens, uint256 deadline) external payable returns (uint256 tokensBought);
    function ethToTokenTransferInput(uint256 minTokens, uint256 deadline, address recipient)
        external
        payable
        returns (uint256 tokensBought);

    /// @notice Buys exactly `tokensBought`. The attached ETH is the maximum; the rest is refunded to the caller.
    function ethToTokenSwapOutput(uint256 tokensBought, uint256 deadline) external payable returns (uint256 ethSold);
    function ethToTokenTransferOutput(uint256 tokensBought, uint256 deadline, address recipient)
        external
        payable
        returns (uint256 ethSold);

    // ---------------------------------------------------------- token to ETH

    /// @notice Sells exactly `tokensSold` for at least `minEth`.
    function tokenToEthSwapInput(uint256 tokensSold, uint256 minEth, uint256 deadline)
        external
        returns (uint256 ethBought);
    function tokenToEthTransferInput(uint256 tokensSold, uint256 minEth, uint256 deadline, address recipient)
        external
        returns (uint256 ethBought);

    /// @notice Buys exactly `ethBought` for at most `maxTokens`.
    function tokenToEthSwapOutput(uint256 ethBought, uint256 maxTokens, uint256 deadline)
        external
        returns (uint256 tokensSold);
    function tokenToEthTransferOutput(uint256 ethBought, uint256 maxTokens, uint256 deadline, address recipient)
        external
        returns (uint256 tokensSold);

    // -------------------------------------------------------- token to token

    /// @notice Sells exactly `tokensSold` for at least `minTokensBought` of `tokenOut`, through ETH.
    /// @param minEthBought Least ETH the first half of the trade may produce.
    function tokenToTokenSwapInput(
        uint256 tokensSold,
        uint256 minTokensBought,
        uint256 minEthBought,
        uint256 deadline,
        address tokenOut
    ) external returns (uint256 tokensBought);
    function tokenToTokenTransferInput(
        uint256 tokensSold,
        uint256 minTokensBought,
        uint256 minEthBought,
        uint256 deadline,
        address recipient,
        address tokenOut
    ) external returns (uint256 tokensBought);

    /// @notice Buys exactly `tokensBought` of `tokenOut` for at most `maxTokensSold`, through ETH.
    /// @param maxEthSold Most ETH the second half of the trade may use.
    function tokenToTokenSwapOutput(
        uint256 tokensBought,
        uint256 maxTokensSold,
        uint256 maxEthSold,
        uint256 deadline,
        address tokenOut
    ) external returns (uint256 tokensSold);
    function tokenToTokenTransferOutput(
        uint256 tokensBought,
        uint256 maxTokensSold,
        uint256 maxEthSold,
        uint256 deadline,
        address recipient,
        address tokenOut
    ) external returns (uint256 tokensSold);

    // ---------------------------------------------------------------- quotes

    /// @notice Tokens received for selling `ethSold`.
    /// @dev Quotes are spot prices that a single trade can move. Never use them as a price oracle.
    function getEthToTokenInputPrice(uint256 ethSold) external view returns (uint256 tokensBought);
    /// @notice ETH needed to buy `tokensBought`.
    function getEthToTokenOutputPrice(uint256 tokensBought) external view returns (uint256 ethSold);
    /// @notice ETH received for selling `tokensSold`.
    function getTokenToEthInputPrice(uint256 tokensSold) external view returns (uint256 ethBought);
    /// @notice Tokens needed to buy `ethBought`.
    function getTokenToEthOutputPrice(uint256 ethBought) external view returns (uint256 tokensSold);
}
