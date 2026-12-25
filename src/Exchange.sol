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

    // ---------------------------------------------------------- ETH to token

    /// @inheritdoc IExchange
    function ethToTokenSwapInput(uint256 minTokens, uint256 deadline) external payable returns (uint256 tokensBought) {
        return _ethToTokenInput(minTokens, deadline, msg.sender);
    }

    /// @inheritdoc IExchange
    function ethToTokenTransferInput(uint256 minTokens, uint256 deadline, address recipient)
        external
        payable
        returns (uint256 tokensBought)
    {
        return _ethToTokenInput(minTokens, deadline, recipient);
    }

    /// @inheritdoc IExchange
    function ethToTokenSwapOutput(uint256 tokensBought, uint256 deadline) external payable returns (uint256 ethSold) {
        return _ethToTokenOutput(tokensBought, deadline, msg.sender);
    }

    /// @inheritdoc IExchange
    function ethToTokenTransferOutput(uint256 tokensBought, uint256 deadline, address recipient)
        external
        payable
        returns (uint256 ethSold)
    {
        return _ethToTokenOutput(tokensBought, deadline, recipient);
    }

    /// @inheritdoc IExchange
    function getEthToTokenInputPrice(uint256 ethSold) external view nonReentrantView returns (uint256 tokensBought) {
        if (ethSold == 0) revert ZeroAmount();
        return Pricing.getInputPrice(ethSold, address(this).balance, _tokenReserve());
    }

    /// @inheritdoc IExchange
    function getEthToTokenOutputPrice(uint256 tokensBought) external view nonReentrantView returns (uint256 ethSold) {
        if (tokensBought == 0) revert ZeroAmount();
        return Pricing.getOutputPrice(tokensBought, address(this).balance, _tokenReserve());
    }

    function _ethToTokenInput(uint256 minTokens, uint256 deadline, address recipient)
        private
        nonReentrant
        beforeDeadline(deadline)
        returns (uint256 tokensBought)
    {
        _checkRecipient(recipient);
        if (msg.value == 0) revert ZeroAmount();

        // The attached ETH is already in the balance, so take it out to get the reserve before the trade.
        tokensBought = Pricing.getInputPrice(msg.value, address(this).balance - msg.value, _tokenReserve());
        if (tokensBought == 0 || tokensBought < minTokens) revert InsufficientOutput();

        IERC20(tokenAddress).safeTransfer(recipient, tokensBought);

        emit TokenPurchase(msg.sender, msg.value, tokensBought);
    }

    function _ethToTokenOutput(uint256 tokensBought, uint256 deadline, address recipient)
        private
        nonReentrant
        beforeDeadline(deadline)
        returns (uint256 ethSold)
    {
        _checkRecipient(recipient);
        if (tokensBought == 0) revert ZeroAmount();

        ethSold = Pricing.getOutputPrice(tokensBought, address(this).balance - msg.value, _tokenReserve());
        if (ethSold > msg.value) revert ExcessiveInput();

        IERC20(tokenAddress).safeTransfer(recipient, tokensBought);
        uint256 refund = msg.value - ethSold;
        if (refund > 0) payable(msg.sender).sendValue(refund);

        emit TokenPurchase(msg.sender, ethSold, tokensBought);
    }

    // ---------------------------------------------------------- token to ETH

    /// @inheritdoc IExchange
    function tokenToEthSwapInput(uint256 tokensSold, uint256 minEth, uint256 deadline)
        external
        returns (uint256 ethBought)
    {
        return _tokenToEthInput(tokensSold, minEth, deadline, msg.sender);
    }

    /// @inheritdoc IExchange
    function tokenToEthTransferInput(uint256 tokensSold, uint256 minEth, uint256 deadline, address recipient)
        external
        returns (uint256 ethBought)
    {
        return _tokenToEthInput(tokensSold, minEth, deadline, recipient);
    }

    /// @inheritdoc IExchange
    function tokenToEthSwapOutput(uint256 ethBought, uint256 maxTokens, uint256 deadline)
        external
        returns (uint256 tokensSold)
    {
        return _tokenToEthOutput(ethBought, maxTokens, deadline, msg.sender);
    }

    /// @inheritdoc IExchange
    function tokenToEthTransferOutput(uint256 ethBought, uint256 maxTokens, uint256 deadline, address recipient)
        external
        returns (uint256 tokensSold)
    {
        return _tokenToEthOutput(ethBought, maxTokens, deadline, recipient);
    }

    /// @inheritdoc IExchange
    function getTokenToEthInputPrice(uint256 tokensSold) external view nonReentrantView returns (uint256 ethBought) {
        if (tokensSold == 0) revert ZeroAmount();
        return Pricing.getInputPrice(tokensSold, _tokenReserve(), address(this).balance);
    }

    /// @inheritdoc IExchange
    function getTokenToEthOutputPrice(uint256 ethBought) external view nonReentrantView returns (uint256 tokensSold) {
        if (ethBought == 0) revert ZeroAmount();
        return Pricing.getOutputPrice(ethBought, _tokenReserve(), address(this).balance);
    }

    function _tokenToEthInput(uint256 tokensSold, uint256 minEth, uint256 deadline, address recipient)
        private
        nonReentrant
        beforeDeadline(deadline)
        returns (uint256 ethBought)
    {
        _checkRecipient(recipient);
        if (tokensSold == 0) revert ZeroAmount();

        ethBought = Pricing.getInputPrice(tokensSold, _tokenReserve(), address(this).balance);
        if (ethBought == 0 || ethBought < minEth) revert InsufficientOutput();

        _pullTokens(tokensSold);
        payable(recipient).sendValue(ethBought);

        emit EthPurchase(msg.sender, tokensSold, ethBought);
    }

    function _tokenToEthOutput(uint256 ethBought, uint256 maxTokens, uint256 deadline, address recipient)
        private
        nonReentrant
        beforeDeadline(deadline)
        returns (uint256 tokensSold)
    {
        _checkRecipient(recipient);
        if (ethBought == 0) revert ZeroAmount();

        tokensSold = Pricing.getOutputPrice(ethBought, _tokenReserve(), address(this).balance);
        if (tokensSold > maxTokens) revert ExcessiveInput();

        _pullTokens(tokensSold);
        payable(recipient).sendValue(ethBought);

        emit EthPurchase(msg.sender, tokensSold, ethBought);
    }

    // -------------------------------------------------------- token to token

    /// @inheritdoc IExchange
    function tokenToTokenSwapInput(
        uint256 tokensSold,
        uint256 minTokensBought,
        uint256 minEthBought,
        uint256 deadline,
        address tokenOut
    ) external returns (uint256 tokensBought) {
        return _tokenToTokenInput(tokensSold, minTokensBought, minEthBought, deadline, msg.sender, tokenOut);
    }

    /// @inheritdoc IExchange
    function tokenToTokenTransferInput(
        uint256 tokensSold,
        uint256 minTokensBought,
        uint256 minEthBought,
        uint256 deadline,
        address recipient,
        address tokenOut
    ) external returns (uint256 tokensBought) {
        return _tokenToTokenInput(tokensSold, minTokensBought, minEthBought, deadline, recipient, tokenOut);
    }

    /// @inheritdoc IExchange
    function tokenToTokenSwapOutput(
        uint256 tokensBought,
        uint256 maxTokensSold,
        uint256 maxEthSold,
        uint256 deadline,
        address tokenOut
    ) external returns (uint256 tokensSold) {
        return _tokenToTokenOutput(tokensBought, maxTokensSold, maxEthSold, deadline, msg.sender, tokenOut);
    }

    /// @inheritdoc IExchange
    function tokenToTokenTransferOutput(
        uint256 tokensBought,
        uint256 maxTokensSold,
        uint256 maxEthSold,
        uint256 deadline,
        address recipient,
        address tokenOut
    ) external returns (uint256 tokensSold) {
        return _tokenToTokenOutput(tokensBought, maxTokensSold, maxEthSold, deadline, recipient, tokenOut);
    }

    function _tokenToTokenInput(
        uint256 tokensSold,
        uint256 minTokensBought,
        uint256 minEthBought,
        uint256 deadline,
        address recipient,
        address tokenOut
    ) private nonReentrant beforeDeadline(deadline) returns (uint256 tokensBought) {
        _checkRecipient(recipient);
        if (tokensSold == 0) revert ZeroAmount();
        IExchange target = _exchangeFor(tokenOut);

        uint256 ethBought = Pricing.getInputPrice(tokensSold, _tokenReserve(), address(this).balance);
        if (ethBought == 0 || ethBought < minEthBought) revert InsufficientOutput();

        _pullTokens(tokensSold);
        tokensBought = target.ethToTokenTransferInput{value: ethBought}(minTokensBought, deadline, recipient);

        emit EthPurchase(msg.sender, tokensSold, ethBought);
    }

    function _tokenToTokenOutput(
        uint256 tokensBought,
        uint256 maxTokensSold,
        uint256 maxEthSold,
        uint256 deadline,
        address recipient,
        address tokenOut
    ) private nonReentrant beforeDeadline(deadline) returns (uint256 tokensSold) {
        _checkRecipient(recipient);
        IExchange target = _exchangeFor(tokenOut);

        // The target sets the ETH price (and rejects a zero amount); this pool then prices that ETH in tokens.
        uint256 ethBought = target.getEthToTokenOutputPrice(tokensBought);
        tokensSold = Pricing.getOutputPrice(ethBought, _tokenReserve(), address(this).balance);
        if (ethBought > maxEthSold || tokensSold > maxTokensSold) revert ExcessiveInput();

        _pullTokens(tokensSold);
        target.ethToTokenTransferOutput{value: ethBought}(tokensBought, deadline, recipient);

        emit EthPurchase(msg.sender, tokensSold, ethBought);
    }

    /// @dev Only exchanges from the same factory are trusted with this pool's ETH.
    function _exchangeFor(address tokenOut) private view returns (IExchange) {
        address target = IFactory(factoryAddress).getExchange(tokenOut);
        if (target == address(0) || target == address(this)) revert InvalidExchange();
        return IExchange(target);
    }

    // --------------------------------------------------------------- helpers

    function _checkRecipient(address recipient) private view {
        if (recipient == address(0) || recipient == address(this)) revert InvalidRecipient();
    }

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
