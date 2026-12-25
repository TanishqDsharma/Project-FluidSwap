// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {Exchange} from "./Exchange.sol";
import {IFactory} from "./interfaces/IFactory.sol";

/// @title Factory
/// @author Tanishq Sharma
/// @notice Deploys and tracks one FluidSwap exchange per token. It has no owner and holds no funds.
contract Factory is IFactory {
    /// @inheritdoc IFactory
    mapping(address token => address exchange) public getExchange;
    /// @inheritdoc IFactory
    mapping(address exchange => address token) public getToken;
    /// @inheritdoc IFactory
    mapping(uint256 id => address token) public getTokenWithId;
    /// @inheritdoc IFactory
    uint256 public tokenCount;

    /// @inheritdoc IFactory
    function createExchange(address token) external returns (address exchange) {
        if (token.code.length == 0) revert InvalidToken();
        if (getExchange[token] != address(0)) revert ExchangeExists();

        exchange = address(new Exchange(token));

        getExchange[token] = exchange;
        getToken[exchange] = token;
        getTokenWithId[++tokenCount] = token;

        emit NewExchange(token, exchange);
    }
}
