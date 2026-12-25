// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import "../src/NativeExchange.sol";
import "forge-std/Test.sol";

contract Suite is Test {
    address actor = address(0xA11CE);
    DemoAsset coin;
    NativeExchange factory;
    Market pool;

    function setUp() public {
        vm.deal(actor, 100 ether);
        vm.startPrank(actor);
        coin = new DemoAsset();
        factory = new NativeExchange();
        pool = factory.create(address(coin));
        coin.faucet(actor, 200 ether);
        coin.approve(address(pool), type(uint256).max);
        vm.stopPrank();
    }

    function testWorkflow() public {
        vm.startPrank(actor);
        pool.join{value: 1 ether}(1 ether, 100 ether, 1);
        pool.trade{value: 0.1 ether}(true, false, 0.1 ether, 8 ether, actor, block.timestamp + 1 hours);
        assertGe(pool.x() * pool.y(), 100 ether * 1 ether);
        pool.trade(false, true, 1e15, 1 ether, actor, block.timestamp);
        pool.leave(pool.balanceOf(actor), 1, 1);
        assertEq(pool.x(), 0);
        vm.stopPrank();
    }

    function testFuzzSwap(uint64 n) public {
        vm.startPrank(actor);
        vm.deal(actor, 30 ether);
        pool.join{value: 1 ether}(1 ether, 100 ether, 1);
        uint256 amount = bound(n, 100, 1 ether);
        pool.trade{value: amount}(true, false, amount, 1, actor, block.timestamp);
        assertGe(pool.x() * pool.y(), 1e38);
    }

    function invariantAccounting() public view {
        assertTrue(pool.x() <= address(pool).balance && pool.y() <= coin.balanceOf(address(pool)));
    }
}
