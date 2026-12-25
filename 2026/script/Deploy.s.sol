// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import "../src/NativeExchange.sol";
import "forge-std/Script.sol";

contract Deploy is Script {
    function run() external {
        address actor = msg.sender;
        vm.startBroadcast(actor);
        DemoAsset coin = new DemoAsset();
        NativeExchange factory = new NativeExchange();
        Market pool = factory.create(address(coin));
        coin.faucet(actor, 200 ether);
        coin.approve(address(pool), type(uint256).max);
        vm.stopBroadcast();
    }
}

contract LocalDemo is Script {
    function run() external {
        address actor = msg.sender;
        vm.startBroadcast(actor);
        DemoAsset coin = new DemoAsset();
        NativeExchange factory = new NativeExchange();
        Market pool = factory.create(address(coin));
        coin.faucet(actor, 200 ether);
        coin.approve(address(pool), type(uint256).max);
        pool.join{value: 1 ether}(1 ether, 100 ether, 1);
        pool.trade{value: 0.1 ether}(true, false, 0.1 ether, 8 ether, actor, block.timestamp + 1 hours);
        vm.stopBroadcast();
    }
}
