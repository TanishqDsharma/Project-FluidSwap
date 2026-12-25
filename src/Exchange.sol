// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Address} from "@openzeppelin/contracts/utils/Address.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {IExchange} from "./interfaces/IExchange.sol";
import {IFactory} from "./interfaces/IFactory.sol";
import {Pricing} from "./libraries/Pricing.sol";

/// @title Exchange
/// @author Tanishq Sharma
/// @notice A Uniswap V1 style ETH/token pool that is also its own LP token.
/// @dev Reserves are the live ETH and token balances, so anything sent here directly is a gift to
///      liquidity providers. There is no `receive` function: ETH only arrives with a call that
///      carries a price limit.
contract Exchange is IExchange, ERC20, ReentrancyGuard {
    using SafeERC20 for IERC20;
    using Address for address payable;

    error NotImplemented();

    /// @inheritdoc IExchange
    uint256 public constant MINIMUM_LIQUIDITY = 1000;
    /// @dev Holder of the locked LP tokens. OpenZeppelin's ERC20 cannot mint to the zero address.
    address private constant LOCKED = 0x000000000000000000000000000000000000dEaD;

    /// @inheritdoc IExchange
    address public immutable tokenAddress;
    /// @inheritdoc IExchange
    address public immutable factoryAddress;

    modifier beforeDeadline(uint256 deadline) {
        if (block.timestamp > deadline) revert Expired();
        _;
    }

    constructor(address token) ERC20("FluidSwap V1", "FLUID-V1") {
        tokenAddress = token;
        factoryAddress = msg.sender;
    }

    // ------------------------------------------------------------- liquidity

    /// @inheritdoc IExchange
    function addLiquidity(uint256 minLiquidity, uint256 maxTokens, uint256 deadline)
        external
        payable
        nonReentrant
        beforeDeadline(deadline)
        returns (uint256 liquidity)
    {
        if (msg.value == 0 || maxTokens == 0) revert ZeroAmount();

        uint256 supply = totalSupply();
        uint256 tokenAmount;

        // Checking supply, not balances, means tokens sent here early cannot block the first deposit.
        if (supply == 0) {
            uint256 initialLiquidity = address(this).balance;
            if (initialLiquidity <= MINIMUM_LIQUIDITY) revert InsufficientLiquidityMinted();

            liquidity = initialLiquidity - MINIMUM_LIQUIDITY;
            tokenAmount = maxTokens;
            _mint(LOCKED, MINIMUM_LIQUIDITY);
        } else {
            uint256 ethReserve = address(this).balance - msg.value;

            liquidity = (msg.value * supply) / ethReserve;
            tokenAmount = (msg.value * _tokenReserve()) / ethReserve + 1;
            if (tokenAmount > maxTokens) revert ExcessiveInput();
        }
        if (liquidity == 0 || liquidity < minLiquidity) revert InsufficientLiquidityMinted();

        _pullTokens(tokenAmount);
        _mint(msg.sender, liquidity);

        emit AddLiquidity(msg.sender, msg.value, tokenAmount);
    }

    /// @inheritdoc IExchange
    function removeLiquidity(uint256 amount, uint256 minEth, uint256 minTokens, uint256 deadline)
        external
        nonReentrant
        beforeDeadline(deadline)
        returns (uint256 ethAmount, uint256 tokenAmount)
    {
        if (amount == 0) revert ZeroAmount();

        uint256 supply = totalSupply();
        _burn(msg.sender, amount);

        ethAmount = (amount * address(this).balance) / supply;
        tokenAmount = (amount * _tokenReserve()) / supply;
        if (ethAmount < minEth || tokenAmount < minTokens) revert InsufficientOutput();

        IERC20(tokenAddress).safeTransfer(msg.sender, tokenAmount);
        payable(msg.sender).sendValue(ethAmount);

        emit RemoveLiquidity(msg.sender, ethAmount, tokenAmount);
    }

    // @@eth2token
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

    function getEthToTokenInputPrice(uint256) external view returns (uint256) {
        revert NotImplemented();
    }

    function getEthToTokenOutputPrice(uint256) external view returns (uint256) {
        revert NotImplemented();
    }
    // @@end-eth2token

    // @@token2eth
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

    function getTokenToEthInputPrice(uint256) external view returns (uint256) {
        revert NotImplemented();
    }

    function getTokenToEthOutputPrice(uint256) external view returns (uint256) {
        revert NotImplemented();
    }
    // @@end-token2eth

    // @@token2token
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
    // @@end-token2token

    // --------------------------------------------------------------- helpers

    function _tokenReserve() private view returns (uint256) {
        return IERC20(tokenAddress).balanceOf(address(this));
    }

    /// @dev Takes tokens from the caller and checks that all of them arrived.
    function _pullTokens(uint256 amount) private {
        uint256 balanceBefore = _tokenReserve();
        IERC20(tokenAddress).safeTransferFrom(msg.sender, address(this), amount);
        if (_tokenReserve() - balanceBefore != amount) revert UnsupportedToken();
    }
}
