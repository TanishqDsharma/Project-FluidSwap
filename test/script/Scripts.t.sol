// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {Test} from "forge-std/Test.sol";
import {Exchange} from "../../src/Exchange.sol";
import {Factory} from "../../src/Factory.sol";
import {Deploy} from "../../script/Deploy.s.sol";
import {LocalDemo} from "../../script/LocalDemo.s.sol";
import {MockERC20} from "../mocks/MockERC20.sol";

contract ScriptsTest is Test {
    function test_Deploy_CreatesAnEmptyFactory() public {
        Factory factory = new Deploy().run();
        assertGt(address(factory).code.length, 0);
        assertEq(factory.tokenCount(), 0);
    }

    function test_LocalDemo_FundsTwoPoolsAndSwaps() public {
        (Factory factory, MockERC20 tokenA, MockERC20 tokenB) = new LocalDemo().run();
        Exchange a = Exchange(factory.getExchange(address(tokenA)));
        Exchange b = Exchange(factory.getExchange(address(tokenB)));

        assertEq(factory.tokenCount(), 2);
        // The demo sells 100 A for B, so ETH moves from pool A to pool B.
        assertLt(address(a).balance, 10 ether);
        assertEq(address(a).balance + address(b).balance, 20 ether);
        assertEq(tokenA.balanceOf(address(a)), 1100 ether);
        assertLt(tokenB.balanceOf(address(b)), 500 ether);
    }

    function test_RevertWhen_LocalDemoRunsOnARealNetwork() public {
        LocalDemo demo = new LocalDemo();
        vm.chainId(1);
        vm.expectRevert(LocalDemo.LocalChainOnly.selector);
        demo.run();
    }
}
