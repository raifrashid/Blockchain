// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {SimpleMultiSigWallet} from "../src/SimpleMultiSigWallet.sol";
import {TestToken} from "../src/TestToken.sol";

contract MultiSigTest is Test {
    SimpleMultiSigWallet public wallet;
    TestToken public token;
    address public owner1 = makeAddr("owner1");
    address public owner2 = makeAddr("owner2");
    address public owner3 = makeAddr("owner3");
    address public recipient = makeAddr("recipient");

    function setUp() public {
        address[] memory owners = new address[](3);
        owners[0] = owner1;
        owners[1] = owner2;
        owners[2] = owner3;
        wallet = new SimpleMultiSigWallet(owners, 2); // 3 owners, 2 approvals required

        vm.deal(address(wallet), 10 ether);
        token = new TestToken();
        token.mint(address(wallet), 1000 ether);
    }

    function testSetupThreeOwnersTwoConfirmations() public {
        assertEq(wallet.getOwners().length, 3);
        assertEq(wallet.numConfirmationsRequired(), 2);
        assertTrue(wallet.isOwner(owner1));
        assertTrue(wallet.isOwner(owner2));
        assertTrue(wallet.isOwner(owner3));
    }

    function testOneApprovalIsInsufficient() public {
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");
        vm.prank(owner1);
        wallet.confirmTransaction(0);

        vm.prank(owner1);
        vm.expectRevert(bytes("Not enough confirmations"));
        wallet.executeTransaction(0);
        assertEq(recipient.balance, 0);
    }

    function testSameOwnerCannotConfirmTwice() public {
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");
        vm.prank(owner1);
        wallet.confirmTransaction(0);

        vm.prank(owner1);
        vm.expectRevert(bytes("Transaction already confirmed"));
        wallet.confirmTransaction(0);
    }

    function testTwoDistinctApprovalsExecuteEthPayment() public {
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");
        vm.prank(owner1);
        wallet.confirmTransaction(0);
        vm.prank(owner2);
        wallet.confirmTransaction(0);

        vm.prank(owner3);
        wallet.executeTransaction(0);

        assertEq(recipient.balance, 1 ether);
        assertEq(address(wallet).balance, 9 ether);
        (,,, bool executed, uint256 numConfirmations) = wallet.getTransaction(0);
        assertTrue(executed);
        assertEq(numConfirmations, 2);
    }

    function testCompletedPaymentExecutesOnlyOnce() public {
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");
        vm.prank(owner1);
        wallet.confirmTransaction(0);
        vm.prank(owner2);
        wallet.confirmTransaction(0);
        vm.prank(owner2);
        wallet.executeTransaction(0);
        assertEq(recipient.balance, 1 ether);

        vm.prank(owner2);
        vm.expectRevert(bytes("Transaction already executed"));
        wallet.executeTransaction(0);
        assertEq(recipient.balance, 1 ether);
    }

    function testTwoApprovalsExecuteTokenPayment() public {
        bytes memory data = abi.encodeWithSignature("transfer(address,uint256)", recipient, 100 ether);
        vm.prank(owner1);
        wallet.submitTransaction(address(token), 0, data);
        vm.prank(owner1);
        wallet.confirmTransaction(0);
        vm.prank(owner3);
        wallet.confirmTransaction(0);
        vm.prank(owner1);
        wallet.executeTransaction(0);

        assertEq(token.balanceOf(recipient), 100 ether);
        assertEq(token.balanceOf(address(wallet)), 900 ether);
    }

    function testNonOwnerCannotSubmitOrConfirm() public {
        vm.prank(recipient);
        vm.expectRevert(bytes("Not an owner"));
        wallet.submitTransaction(recipient, 1 ether, "");

        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");
        vm.prank(recipient);
        vm.expectRevert(bytes("Not an owner"));
        wallet.confirmTransaction(0);
    }
}
