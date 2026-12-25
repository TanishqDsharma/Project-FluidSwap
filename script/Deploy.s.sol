// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {Script, console} from "forge-std/Script.sol";
import {Factory} from "../src/Factory.sol";

/// @notice Deploys the factory. Exchanges are then created with `createExchange(token)`.
contract Deploy is Script {
    function run() external returns (Factory factory) {
        vm.startBroadcast();
        factory = new Factory();
        vm.stopBroadcast();
        console.log("Factory:", address(factory));
    }
}
