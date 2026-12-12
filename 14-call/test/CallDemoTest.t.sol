// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {CallDemo} from "../src/CallDemo.sol";
import {Receiver} from "../src/Receiver.sol";

contract CallDemoTest is Test {
    CallDemo public callDemo;
    Receiver public receiver;
    address public user = makeAddr("user");

    function setUp() public {
        callDemo = new CallDemo();
        receiver = new Receiver();
        vm.deal(user, 10 ether);
    }

    function testCallSetNumberUpdatesReceiverStorage() public {
        bool success = callDemo.callSetNumber(address(receiver), 42);
        assertTrue(success);
        assertEq(receiver.number(), 42);
    }

    function testCallSetMessageUpdatesReceiverStorage() public {
        bool success = callDemo.callSetMessage(address(receiver), "hello");
        assertTrue(success);
        assertEq(receiver.message(), "hello");
    }

    function testCallOverwritesPreviousValues() public {
        callDemo.callSetNumber(address(receiver), 1);
        callDemo.callSetNumber(address(receiver), 2);
        assertEq(receiver.number(), 2);
    }

    function testSendEthViaCall() public {
        vm.prank(user);
        bool success = callDemo.sendEth{value: 1 ether}(payable(address(receiver)));
        assertTrue(success);
        assertEq(address(receiver).balance, 1 ether);
        assertEq(user.balance, 9 ether);
    }

    // Receiver ke setters kuch return nahi karte, is liye low-level call ka
    // returned data khaali (length 0) hota hai; success flag true hota hai.
    function testLowLevelCallReturnsSuccessAndEmptyData() public {
        (bool success, bytes memory data) =
            address(receiver).call(abi.encodeWithSignature("setNumber(uint256)", 123));
        assertTrue(success);
        assertEq(data.length, 0);
        assertEq(receiver.number(), 123);
    }

    function testCallToMissingFunctionFails() public {
        // Receiver mein ye function nahi hai aur fallback bhi nahi,
        // is liye low-level call ka success flag false aata hai.
        (bool success,) = address(receiver).call(abi.encodeWithSignature("doesNotExist()"));
        assertFalse(success);
    }
}
