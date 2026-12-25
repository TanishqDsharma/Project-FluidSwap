// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import "../src/NativeExchange.sol";
import "forge-std/Test.sol";

contract Boundaries is Test {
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

    function testMarketBoundaries() public {
        vm.startPrank(actor);
        DemoAsset asset = new DemoAsset();
        asset.faucet(actor, 1000 ether);
        Market market = new Market(address(0), address(asset), actor);
        asset.approve(address(market), type(uint256).max);
        vm.expectRevert();
        market.join(0, 1, 1);
        vm.expectRevert();
        market.join{value: 1 ether}(1 ether, 100 ether, 100 ether);
        market.join{value: 1 ether}(1 ether, 100 ether, 1);
        vm.expectRevert();
        market.join{value: 1 ether}(1 ether, 99 ether, 1);
        market.join{value: 1 ether}(1 ether, 100 ether, 1);
        vm.expectRevert();
        market.leave(1 ether, 10 ether, 0);
        vm.expectRevert();
        market.trade(true, false, 1, 1, actor, 0);
        vm.expectRevert();
        market.trade(false, true, 1 ether, 1, actor, block.timestamp);
        vm.expectRevert();
        market.trade(true, false, 1 ether, 200 ether, actor, block.timestamp);
        vm.expectRevert();
        market.trade(true, false, 1 ether, 1, actor, block.timestamp);
        market.trade(false, true, 0.1 ether, 20 ether, actor, block.timestamp);
        market.trade{value: 0.1 ether}(true, false, 0.1 ether, 1, actor, block.timestamp);
        market.leave(market.balanceOf(actor), 1, 1);
        assertEq(market.totalSupply(), 0);
    }

    function testDuplicate() public {
        vm.expectRevert();
        factory.create(address(coin));
    }

    function testMarketConfiguration() public {
        vm.expectRevert();
        new Market(actor, actor, actor);
        vm.startPrank(actor);
        DemoAsset t = new DemoAsset();
        Market m = new Market(address(0), address(t), actor);
        t.faucet(actor, 2 ether);
        t.approve(address(m), 2 ether);
        m.join{value: 1 ether}(1 ether, 1 ether, 1);
        vm.expectRevert();
        m.trade{value: 1}(true, false, 1, 0, actor, block.timestamp);
        vm.expectRevert();
        m.trade(false, true, 1 ether + 1, 1, actor, block.timestamp);
        vm.expectRevert();
        m.trade(false, false, 10, 1, address(0), block.timestamp);
    }
}
