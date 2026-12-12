// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {WETH} from "../src/WETH.sol";

contract WETHTest is Test {
    WETH public weth;
    address public user = makeAddr("user");
    address public spender = makeAddr("spender");

    event Deposit(address indexed dst, uint256 wad);
    event Withdrawal(address indexed src, uint256 wad);

    function setUp() public {
        weth = new WETH();
        vm.deal(user, 10 ether);
    }

    function testDepositMintsWeth() public {
        vm.prank(user);
        weth.deposit{value: 1 ether}();
        assertEq(weth.balanceOf(user), 1 ether);
        assertEq(address(weth).balance, 1 ether);
        assertEq(user.balance, 9 ether);
    }

    function testDepositEmitsEvent() public {
        vm.expectEmit(true, false, false, true, address(weth));
        emit Deposit(user, 1 ether);
        vm.prank(user);
        weth.deposit{value: 1 ether}();
    }

    function testReceiveDeposits() public {
        vm.prank(user);
        (bool success, ) = address(weth).call{value: 1 ether}("");
        assertTrue(success);
        assertEq(weth.balanceOf(user), 1 ether);
    }

    function testWithdrawBurnsWethAndReturnsEth() public {
        vm.startPrank(user);
        weth.deposit{value: 2 ether}();
        weth.withdraw(1 ether);
        vm.stopPrank();
        assertEq(weth.balanceOf(user), 1 ether);
        assertEq(user.balance, 9 ether);
        assertEq(address(weth).balance, 1 ether);
    }

    function testWithdrawEmitsEvent() public {
        vm.prank(user);
        weth.deposit{value: 1 ether}();
        vm.expectEmit(true, false, false, true, address(weth));
        emit Withdrawal(user, 1 ether);
        vm.prank(user);
        weth.withdraw(1 ether);
    }

    function testWithdrawMoreThanBalanceReverts() public {
        vm.prank(user);
        weth.deposit{value: 1 ether}();
        vm.prank(user);
        vm.expectRevert(WETH.WETH__InsufficientBalance.selector);
        weth.withdraw(2 ether);
    }

    function testTotalSupplyEqualsEthBalance() public {
        vm.prank(user);
        weth.deposit{value: 3 ether}();
        assertEq(weth.totalSupply(), 3 ether);
        assertEq(weth.totalSupply(), address(weth).balance);
    }

    function testTransfer() public {
        vm.startPrank(user);
        weth.deposit{value: 2 ether}();
        weth.transfer(spender, 1 ether);
        vm.stopPrank();
        assertEq(weth.balanceOf(user), 1 ether);
        assertEq(weth.balanceOf(spender), 1 ether);
    }

    function testApproveAndTransferFrom() public {
        vm.startPrank(user);
        weth.deposit{value: 2 ether}();
        weth.approve(spender, 1 ether);
        vm.stopPrank();
        assertEq(weth.allowance(user, spender), 1 ether);
        vm.prank(spender);
        weth.transferFrom(user, spender, 1 ether);
        assertEq(weth.balanceOf(spender), 1 ether);
        assertEq(weth.allowance(user, spender), 0);
    }

    function testTransferFromWithoutAllowanceReverts() public {
        vm.prank(user);
        weth.deposit{value: 1 ether}();
        vm.prank(spender);
        vm.expectRevert(WETH.WETH__InsufficientAllowance.selector);
        weth.transferFrom(user, spender, 1 ether);
    }

    function testTransferMoreThanBalanceReverts() public {
        vm.prank(user);
        weth.deposit{value: 1 ether}();
        vm.prank(user);
        vm.expectRevert(WETH.WETH__InsufficientBalance.selector);
        weth.transfer(spender, 2 ether);
    }

    function testFuzzDepositAndWithdraw(uint256 amount) public {
        amount = bound(amount, 1, 10 ether);
        vm.startPrank(user);
        weth.deposit{value: amount}();
        assertEq(weth.balanceOf(user), amount);
        weth.withdraw(amount);
        vm.stopPrank();
        assertEq(weth.balanceOf(user), 0);
        assertEq(user.balance, 10 ether);
    }
}
