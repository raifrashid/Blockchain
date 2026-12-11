// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;
import {Test} from "forge-std/Test.sol";
import {BoxV1} from "../src/BoxV1.sol";
import {BoxV2} from "../src/BoxV2.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
contract BoxUUPSProxyTest is Test {
    BoxV1 boxV1; ERC1967Proxy proxy; address owner; address attacker;
    function setUp() public {
        owner = makeAddr("owner"); attacker = makeAddr("attacker");
        boxV1 = new BoxV1();
        bytes memory initData = abi.encodeCall(BoxV1.initialize, (42));
        vm.prank(owner);
        proxy = new ERC1967Proxy(address(boxV1), initData);
    }
    function testInitializeThroughProxy() public view {
        assertEq(BoxV1(address(proxy)).number(), 42);
        assertEq(BoxV1(address(proxy)).owner(), owner);
    }
    function testSetValueThroughProxy() public {
        BoxV1(address(proxy)).setNumber(100);
        assertEq(BoxV1(address(proxy)).number(), 100);
    }
    function testUpgradeKeepsAddressAndValueAndAddsIncrement() public {
        BoxV1(address(proxy)).setNumber(100);
        BoxV2 boxV2 = new BoxV2();
        vm.prank(owner);
        BoxV1(address(proxy)).upgradeToAndCall(address(boxV2), "");
        assertEq(BoxV2(address(proxy)).number(), 100);
        BoxV2(address(proxy)).increment();
        assertEq(BoxV2(address(proxy)).number(), 101);
        BoxV2(address(proxy)).setNumber(7);
        assertEq(BoxV2(address(proxy)).number(), 7);
    }
    function testNonOwnerCannotUpgrade() public {
        BoxV2 boxV2 = new BoxV2();
        vm.prank(attacker);
        vm.expectRevert();
        BoxV1(address(proxy)).upgradeToAndCall(address(boxV2), "");
    }
    function testCannotInitializeTwice() public {
        vm.expectRevert();
        BoxV1(address(proxy)).initialize(1);
    }
    function testImplementationCannotBeInitialized() public {
        vm.expectRevert();
        boxV1.initialize(1);
    }
}
