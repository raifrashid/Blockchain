// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {FaizyToken} from "../src/FaizyToken.sol";

contract ERC20Test is Test {
    FaizyToken public token;
    address public alice = makeAddr("alice");
    address public bob = makeAddr("bob");
    address public spender = makeAddr("spender");

    function setUp() public {
        token = new FaizyToken(); // test contract is owner
        token.mint(alice, 100 ether);
    }

    function testTransferBetweenTwoWallets() public {
        vm.prank(alice);
        token.transfer(bob, 30 ether);
        assertEq(token.balanceOf(alice), 70 ether);
        assertEq(token.balanceOf(bob), 30 ether);
    }

    function testApproveAndTransferFromLimitedAmount() public {
        vm.prank(alice);
        token.approve(spender, 25 ether);
        assertEq(token.allowance(alice, spender), 25 ether);

        vm.prank(spender);
        token.transferFrom(alice, bob, 10 ether);
        assertEq(token.balanceOf(alice), 90 ether);
        assertEq(token.balanceOf(bob), 10 ether);
        assertEq(token.allowance(alice, spender), 15 ether);
    }

    function testTransferFromAboveAllowanceReverts() public {
        vm.prank(alice);
        token.approve(spender, 5 ether);
        vm.prank(spender);
        vm.expectRevert();
        token.transferFrom(alice, bob, 6 ether);
    }
}
