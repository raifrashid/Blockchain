// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {BridgeToken} from "../src/BridgeToken.sol";
import {CCIPSender} from "../src/CCIPSender.sol";
import {CCIPReceiver, TokenReceiver} from "../src/CCIPReceiver.sol";
import {Client} from "../src/libraries/Client.sol";
import {MockCCIPRouter} from "./mocks/MockCCIPRouter.sol";

contract ChainlinkCCIPTest is Test {
    // Real CCIP chain selectors, used here only as identifiers.
    uint64 public constant SOURCE_CHAIN_SELECTOR = 14767482510784806043; // Avalanche Fuji
    uint64 public constant DESTINATION_CHAIN_SELECTOR = 16015286601757825753; // Ethereum Sepolia

    uint256 public constant FEE = 0.1 ether;
    uint256 public constant USER_BALANCE = 100 ether;
    uint256 public constant SENDER_LINK_BALANCE = 1 ether;
    uint256 public constant BRIDGE_AMOUNT = 10 ether;

    BridgeToken public link;
    BridgeToken public token;
    MockCCIPRouter public router;
    CCIPSender public sender;
    TokenReceiver public receiver;

    address public user = makeAddr("user");
    address public recipient = makeAddr("recipient");

    function setUp() public {
        link = new BridgeToken("Chainlink Token", "LINK");
        token = new BridgeToken("Bridge Test Token", "BTT");
        router = new MockCCIPRouter(FEE, SOURCE_CHAIN_SELECTOR);
        sender = new CCIPSender(address(router), address(link));
        receiver = new TokenReceiver(address(router));

        sender.allowlistDestinationChain(DESTINATION_CHAIN_SELECTOR, true);
        sender.setDestinationReceiver(DESTINATION_CHAIN_SELECTOR, address(receiver));

        token.mint(user, USER_BALANCE);
        link.mint(address(sender), SENDER_LINK_BALANCE);
    }

    function testFullBridgeFlow() public {
        vm.prank(user);
        token.approve(address(sender), BRIDGE_AMOUNT);

        vm.prank(user);
        bytes32 messageId = sender.sendTokens(DESTINATION_CHAIN_SELECTOR, recipient, address(token), BRIDGE_AMOUNT);

        // Message ID is issued and traceable end to end.
        assertTrue(messageId != bytes32(0));
        assertEq(messageId, router.lastMessageId());
        assertEq(receiver.lastMessageId(), messageId);
        assertEq(receiver.lastSourceChainSelector(), SOURCE_CHAIN_SELECTOR);
        assertEq(receiver.lastSender(), address(sender));
        assertEq(receiver.lastRecipient(), recipient);

        // Tokens moved from user to recipient; nothing is stuck in between.
        assertEq(token.balanceOf(user), USER_BALANCE - BRIDGE_AMOUNT);
        assertEq(token.balanceOf(recipient), BRIDGE_AMOUNT);
        assertEq(token.balanceOf(address(sender)), 0);
        assertEq(token.balanceOf(address(receiver)), 0);

        // CCIP fee was paid in LINK from the sender contract to the router.
        assertEq(link.balanceOf(address(sender)), SENDER_LINK_BALANCE - FEE);
        assertEq(link.balanceOf(address(router)), FEE);
    }

    function testNonAllowlistedChainReverts() public {
        uint64 otherChainSelector = 999;

        vm.prank(user);
        token.approve(address(sender), BRIDGE_AMOUNT);

        vm.startPrank(user);
        vm.expectRevert(
            abi.encodeWithSelector(CCIPSender.DestinationChainNotAllowlisted.selector, otherChainSelector)
        );
        sender.sendTokens(otherChainSelector, recipient, address(token), BRIDGE_AMOUNT);
        vm.stopPrank();
    }

    function testInsufficientLinkFeeBalanceReverts() public {
        uint256 tooHighFee = SENDER_LINK_BALANCE + 1 ether;
        router.setFee(tooHighFee);

        vm.prank(user);
        token.approve(address(sender), BRIDGE_AMOUNT);

        vm.startPrank(user);
        vm.expectRevert(
            abi.encodeWithSelector(CCIPSender.InsufficientLinkBalance.selector, SENDER_LINK_BALANCE, tooHighFee)
        );
        sender.sendTokens(DESTINATION_CHAIN_SELECTOR, recipient, address(token), BRIDGE_AMOUNT);
        vm.stopPrank();
    }

    function testOnlyRouterCanCallCcipReceive() public {
        Client.Any2EVMMessage memory message = Client.Any2EVMMessage({
            messageId: keccak256("fake-message"),
            sourceChainSelector: SOURCE_CHAIN_SELECTOR,
            sender: abi.encode(address(sender)),
            data: abi.encode(recipient),
            destTokenAmounts: new Client.EVMTokenAmount[](0)
        });

        vm.startPrank(user);
        vm.expectRevert(abi.encodeWithSelector(CCIPReceiver.OnlyRouter.selector, user));
        receiver.ccipReceive(message);
        vm.stopPrank();
    }
}
