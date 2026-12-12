// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {Logic} from "../src/Logic.sol";
import {Proxy} from "../src/Proxy.sol";

contract ProxyTest is Test {
    Logic public logic;
    Proxy public proxy;
    address public user = makeAddr("user");

    function setUp() public {
        logic = new Logic();
        proxy = new Proxy(address(logic));
    }

    function testImplementationIsSet() public view {
        assertEq(proxy.implementation(), address(logic));
    }

    function testDelegatecallSetNumberWritesProxyStorage() public {
        vm.prank(user);
        proxy.setNumber(42);
        // Value Proxy ke storage mein likhi gayi
        assertEq(proxy.number(), 42);
        // Logic ke apne storage mein kuch nahi badla
        assertEq(logic.number(), 0);
    }

    function testDelegatecallSetMessageWritesProxyStorage() public {
        vm.prank(user);
        proxy.setMessage("hello");
        assertEq(proxy.message(), "hello");
        assertEq(logic.message(), "");
    }

    function testDirectLogicCallDoesNotAffectProxy() public {
        logic.setNumber(7);
        logic.setMessage("direct");
        assertEq(logic.number(), 7);
        assertEq(logic.message(), "direct");
        // Proxy ka storage alag hai, wahan kuch nahi badla
        assertEq(proxy.number(), 0);
        assertEq(proxy.message(), "");
    }

    function testDelegatecallOverwritesProxyValue() public {
        proxy.setNumber(1);
        proxy.setNumber(2);
        assertEq(proxy.number(), 2);
        assertEq(logic.number(), 0);
    }
}
