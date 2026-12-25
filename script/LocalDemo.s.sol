// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {Script, console} from "forge-std/Script.sol";
import {Exchange} from "../src/Exchange.sol";
import {Factory} from "../src/Factory.sol";
import {MockERC20} from "../test/mocks/MockERC20.sol";

/// @notice Sets up two pools with test tokens on a local chain and swaps one token for the other.
contract LocalDemo is Script {
    /// @notice The demo tokens can be minted by anyone, so they must never reach a real network.
    error LocalChainOnly();

    function run() external returns (Factory factory, MockERC20 tokenA, MockERC20 tokenB) {
        if (block.chainid != 31337) revert LocalChainOnly();
        uint256 deadline = block.timestamp + 1 hours;

        vm.startBroadcast();
        (, address sender,) = vm.readCallers();
        factory = new Factory();
        tokenA = new MockERC20("Demo Token A", "DTA", 18);
        tokenB = new MockERC20("Demo Token B", "DTB", 18);
        Exchange poolA = _createPool(sender, factory, tokenA, 10 ether, 1000 ether, deadline);
        Exchange poolB = _createPool(sender, factory, tokenB, 10 ether, 500 ether, deadline);

        tokenA.mint(sender, 100 ether);
        uint256 bought = poolA.tokenToTokenSwapInput(100 ether, 1, 1, deadline, address(tokenB));
        vm.stopBroadcast();

        console.log("Factory:", address(factory));
        console.log("Token A:", address(tokenA), "pool:", address(poolA));
        console.log("Token B:", address(tokenB), "pool:", address(poolB));
        console.log("Sold 100 A for this many B (18 decimals):", bought);
    }

    function _createPool(
        address sender,
        Factory factory,
        MockERC20 token,
        uint256 ethAmount,
        uint256 tokenAmount,
        uint256 deadline
    ) private returns (Exchange pool) {
        pool = Exchange(factory.createExchange(address(token)));
        token.mint(sender, tokenAmount);
        token.approve(address(pool), type(uint256).max);
        pool.addLiquidity{value: ethAmount}(0, tokenAmount, deadline);
    }
}
