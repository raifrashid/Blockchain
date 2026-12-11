// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {BridgeToken} from "../src/BridgeToken.sol";
import {SourceBridge} from "../src/SourceBridge.sol";
import {DestinationBridge} from "../src/DestinationBridge.sol";

contract CustomBridgeTest is Test {
    uint64 internal constant DESTINATION_CHAIN_ID = 84_532;
    uint64 internal constant UNLISTED_CHAIN_ID = 999;
    uint256 internal constant INITIAL_SUPPLY = 1_000_000 ether;

    BridgeToken internal sourceToken;
    BridgeToken internal destinationToken;
    SourceBridge internal sourceBridge;
    DestinationBridge internal destinationBridge;

    address internal user = makeAddr("user");
    address internal recipient = makeAddr("recipient");
    address internal relayer = makeAddr("backendRelayer");
    address internal attacker = makeAddr("attacker");

    event TokensBurned(
        uint256 indexed transferId,
        address indexed sender,
        address indexed recipient,
        uint256 amount,
        uint64 destinationChainId
    );
    event TokensMinted(uint256 indexed transferId, address indexed recipient, uint256 amount);

    function setUp() public {
        // Two token/bridge deployments simulate the source and destination chains.
        sourceToken = new BridgeToken("Bridge Token", "BRG");
        destinationToken = new BridgeToken("Bridge Token", "BRG");

        sourceBridge = new SourceBridge(address(sourceToken));
        destinationBridge = new DestinationBridge(address(destinationToken), relayer);

        sourceToken.setBridge(address(sourceBridge));
        destinationToken.setBridge(address(destinationBridge));
        sourceBridge.setDestinationChainAllowed(DESTINATION_CHAIN_ID, true);

        sourceToken.transfer(user, 1_000 ether);
    }

    function testFullBridgeFlowBurnsOnSourceAndMintsOnDestination() public {
        assertEq(sourceToken.balanceOf(user), 1_000 ether);
        assertEq(sourceToken.totalSupply(), INITIAL_SUPPLY);
        assertEq(destinationToken.balanceOf(recipient), 0);
        assertEq(destinationToken.totalSupply(), INITIAL_SUPPLY);

        vm.expectEmit(true, true, true, true, address(sourceBridge));
        emit TokensBurned(1, user, recipient, 100 ether, DESTINATION_CHAIN_ID);

        vm.prank(user);
        uint256 transferId = sourceBridge.bridgeTokens(100 ether, DESTINATION_CHAIN_ID, recipient);

        assertEq(transferId, 1);
        assertTrue(sourceBridge.sentTransfers(1));
        assertEq(sourceBridge.nextTransferId(), 2);
        assertEq(sourceToken.balanceOf(user), 900 ether);
        assertEq(sourceToken.totalSupply(), INITIAL_SUPPLY - 100 ether);

        vm.expectEmit(true, true, false, true, address(destinationBridge));
        emit TokensMinted(1, recipient, 100 ether);

        vm.prank(relayer);
        destinationBridge.mintFromBridge(transferId, recipient, 100 ether);

        assertTrue(destinationBridge.processedTransfers(1));
        assertEq(destinationToken.balanceOf(recipient), 100 ether);
        assertEq(destinationToken.totalSupply(), INITIAL_SUPPLY + 100 ether);
    }

    function testReplayedTransferIdReverts() public {
        uint256 transferId = _bridge(100 ether);
        _relayMint(transferId, 100 ether);

        vm.prank(relayer);
        vm.expectRevert(
            abi.encodeWithSelector(DestinationBridge.DestinationBridge__AlreadyProcessed.selector, transferId)
        );
        destinationBridge.mintFromBridge(transferId, recipient, 100 ether);

        assertEq(destinationToken.balanceOf(recipient), 100 ether);
        assertEq(destinationToken.totalSupply(), INITIAL_SUPPLY + 100 ether);
    }

    function testNonRelayerCannotMint() public {
        uint256 transferId = _bridge(100 ether);

        vm.prank(attacker);
        vm.expectRevert(DestinationBridge.DestinationBridge__NotRelayer.selector);
        destinationBridge.mintFromBridge(transferId, recipient, 100 ether);

        assertFalse(destinationBridge.processedTransfers(transferId));
        assertEq(destinationToken.balanceOf(recipient), 0);
    }

    function testBridgeToNonAllowlistedChainReverts() public {
        vm.prank(user);
        vm.expectRevert(
            abi.encodeWithSelector(
                SourceBridge.SourceBridge__DestinationChainNotAllowed.selector, UNLISTED_CHAIN_ID
            )
        );
        sourceBridge.bridgeTokens(100 ether, UNLISTED_CHAIN_ID, recipient);

        assertEq(sourceToken.balanceOf(user), 1_000 ether);
        assertEq(sourceToken.totalSupply(), INITIAL_SUPPLY);
        assertEq(sourceBridge.nextTransferId(), 1);
        assertFalse(sourceBridge.sentTransfers(1));
    }

    function testZeroAmountBridgeReverts() public {
        vm.prank(user);
        vm.expectRevert(SourceBridge.SourceBridge__ZeroAmount.selector);
        sourceBridge.bridgeTokens(0, DESTINATION_CHAIN_ID, recipient);

        assertEq(sourceToken.balanceOf(user), 1_000 ether);
        assertEq(sourceBridge.nextTransferId(), 1);
    }

    function testZeroRecipientBridgeReverts() public {
        vm.prank(user);
        vm.expectRevert(SourceBridge.SourceBridge__ZeroAddress.selector);
        sourceBridge.bridgeTokens(100 ether, DESTINATION_CHAIN_ID, address(0));

        assertEq(sourceToken.balanceOf(user), 1_000 ether);
        assertEq(sourceBridge.nextTransferId(), 1);
    }

    function testSecondBridgeUsesNextTransferIdAndProcessesIndependently() public {
        uint256 firstTransferId = _bridge(100 ether);
        _relayMint(firstTransferId, 100 ether);

        uint256 secondTransferId = _bridge(25 ether);
        _relayMint(secondTransferId, 25 ether);

        assertEq(firstTransferId, 1);
        assertEq(secondTransferId, 2);
        assertEq(sourceBridge.nextTransferId(), 3);
        assertTrue(sourceBridge.sentTransfers(1));
        assertTrue(sourceBridge.sentTransfers(2));
        assertTrue(destinationBridge.processedTransfers(1));
        assertTrue(destinationBridge.processedTransfers(2));

        assertEq(sourceToken.balanceOf(user), 875 ether);
        assertEq(sourceToken.totalSupply(), INITIAL_SUPPLY - 125 ether);
        assertEq(destinationToken.balanceOf(recipient), 125 ether);
        assertEq(destinationToken.totalSupply(), INITIAL_SUPPLY + 125 ether);
    }

    function testOnlyConfiguredBridgeCanMintOrBurnToken() public {
        vm.prank(attacker);
        vm.expectRevert(BridgeToken.BridgeToken__NotBridge.selector);
        destinationToken.mint(attacker, 100 ether);

        vm.prank(attacker);
        vm.expectRevert(BridgeToken.BridgeToken__NotBridge.selector);
        sourceToken.burn(user, 100 ether);

        assertEq(sourceToken.balanceOf(user), 1_000 ether);
        assertEq(destinationToken.balanceOf(attacker), 0);
    }

    function _bridge(uint256 amount) internal returns (uint256 transferId) {
        vm.prank(user);
        transferId = sourceBridge.bridgeTokens(amount, DESTINATION_CHAIN_ID, recipient);
    }

    function _relayMint(uint256 transferId, uint256 amount) internal {
        vm.prank(relayer);
        destinationBridge.mintFromBridge(transferId, recipient, amount);
    }
}
