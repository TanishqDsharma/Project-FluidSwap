// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {IExchange} from "./interfaces/IExchange.sol";

contract Exchange is IExchange, ERC20 {
    error NotImplemented();

    uint256 public constant MINIMUM_LIQUIDITY = 1000;
    address public immutable tokenAddress;
    address public immutable factoryAddress;

    constructor(address token) ERC20("FluidSwap V1", "FLUID-V1") {
        tokenAddress = token;
        factoryAddress = msg.sender;
    }

    function addLiquidity(uint256, uint256, uint256) external payable returns (uint256) {
        revert NotImplemented();
    }

    function removeLiquidity(uint256, uint256, uint256, uint256) external returns (uint256, uint256) {
        revert NotImplemented();
    }

    function ethToTokenSwapInput(uint256, uint256) external payable returns (uint256) {
        revert NotImplemented();
    }

    function ethToTokenTransferInput(uint256, uint256, address) external payable returns (uint256) {
        revert NotImplemented();
    }

    function ethToTokenSwapOutput(uint256, uint256) external payable returns (uint256) {
        revert NotImplemented();
    }

    function ethToTokenTransferOutput(uint256, uint256, address) external payable returns (uint256) {
        revert NotImplemented();
    }

    function tokenToEthSwapInput(uint256, uint256, uint256) external returns (uint256) {
        revert NotImplemented();
    }

    function tokenToEthTransferInput(uint256, uint256, uint256, address) external returns (uint256) {
        revert NotImplemented();
    }

    function tokenToEthSwapOutput(uint256, uint256, uint256) external returns (uint256) {
        revert NotImplemented();
    }

    function tokenToEthTransferOutput(uint256, uint256, uint256, address) external returns (uint256) {
        revert NotImplemented();
    }

    function tokenToTokenSwapInput(uint256, uint256, uint256, uint256, address) external returns (uint256) {
        revert NotImplemented();
    }

    function tokenToTokenTransferInput(uint256, uint256, uint256, uint256, address, address)
        external
        returns (uint256)
    {
        revert NotImplemented();
    }

    function tokenToTokenSwapOutput(uint256, uint256, uint256, uint256, address) external returns (uint256) {
        revert NotImplemented();
    }

    function tokenToTokenTransferOutput(uint256, uint256, uint256, uint256, address, address)
        external
        returns (uint256)
    {
        revert NotImplemented();
    }

    function getEthToTokenInputPrice(uint256) external view returns (uint256) {
        revert NotImplemented();
    }

    function getEthToTokenOutputPrice(uint256) external view returns (uint256) {
        revert NotImplemented();
    }

    function getTokenToEthInputPrice(uint256) external view returns (uint256) {
        revert NotImplemented();
    }

    function getTokenToEthOutputPrice(uint256) external view returns (uint256) {
        revert NotImplemented();
    }
}
