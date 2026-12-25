// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

/// @title IFactory
/// @notice Registry that deploys one exchange per token.
interface IFactory {
    event NewExchange(address indexed token, address indexed exchange);

    /// @notice The address holds no contract code, so it cannot be a token.
    error InvalidToken();
    /// @notice The token already has an exchange. Splitting liquidity would worsen prices.
    error ExchangeExists();

    /// @notice Deploys the exchange for `token`. Anyone may call this, once per token.
    function createExchange(address token) external returns (address exchange);

    /// @notice Exchange for `token`, or the zero address if there is none.
    function getExchange(address token) external view returns (address exchange);

    /// @notice Token traded by `exchange`, or the zero address if this factory did not deploy it.
    function getToken(address exchange) external view returns (address token);

    /// @notice Token by creation order. The first id is 1; unknown ids return the zero address.
    function getTokenWithId(uint256 id) external view returns (address token);

    /// @notice Number of exchanges deployed.
    function tokenCount() external view returns (uint256 count);
}
