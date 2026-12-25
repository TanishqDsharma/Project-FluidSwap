// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {Exchange} from "../../src/Exchange.sol";
import {IFactory} from "../../src/interfaces/IFactory.sol";
import {MockERC20} from "../mocks/MockERC20.sol";
import {Base} from "../Base.t.sol";

contract FactoryTest is Base {
    MockERC20 internal other;

    function setUp() public override {
        super.setUp();
        other = new MockERC20("Token B", "TKB", 18);
    }

    function test_CreateExchange_ReturnsAndRegistersTheExchange() public {
        address created = factory.createExchange(address(other));

        assertGt(created.code.length, 0);
        assertEq(factory.getExchange(address(other)), created);
        assertEq(factory.getToken(created), address(other));
    }

    function test_CreateExchange_LinksExchangeToTokenAndFactory() public view {
        assertEq(exchange.tokenAddress(), address(token));
        assertEq(exchange.factoryAddress(), address(factory));
        assertEq(exchange.name(), "FluidSwap V1");
        assertEq(exchange.symbol(), "FLUID-V1");
    }

    function test_CreateExchange_NumbersTokensFromOne() public {
        assertEq(factory.tokenCount(), 1);
        factory.createExchange(address(other));

        assertEq(factory.tokenCount(), 2);
        assertEq(factory.getTokenWithId(1), address(token));
        assertEq(factory.getTokenWithId(2), address(other));
    }

    function test_CreateExchange_EmitsNewExchange() public {
        address expected = vm.computeCreateAddress(address(factory), vm.getNonce(address(factory)));
        vm.expectEmit(address(factory));
        emit IFactory.NewExchange(address(other), expected);
        factory.createExchange(address(other));
    }

    function test_CreateExchange_IsOpenToAnyone() public {
        vm.prank(trader);
        address created = factory.createExchange(address(other));
        assertEq(Exchange(created).factoryAddress(), address(factory));
    }

    function test_Lookups_ReturnZeroWhenUnknown() public view {
        assertEq(factory.getExchange(address(other)), address(0));
        assertEq(factory.getToken(address(other)), address(0));
        assertEq(factory.getTokenWithId(0), address(0));
        assertEq(factory.getTokenWithId(2), address(0));
    }

    function test_RevertWhen_TokenIsZeroAddress() public {
        vm.expectRevert(IFactory.InvalidToken.selector);
        factory.createExchange(address(0));
    }

    function test_RevertWhen_TokenHasNoCode() public {
        vm.expectRevert(IFactory.InvalidToken.selector);
        factory.createExchange(makeAddr("not a contract"));
    }

    function test_RevertWhen_ExchangeAlreadyExists() public {
        vm.expectRevert(IFactory.ExchangeExists.selector);
        factory.createExchange(address(token));
    }
}
