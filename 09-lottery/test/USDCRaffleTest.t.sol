// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {Vm} from "forge-std/Vm.sol";
import {MockVRFCoordinator} from "./mocks/MockVRFCoordinator.sol";
import {USDCRaffle} from "../src/USDCRaffle.sol";
import {MockUSDC} from "./mocks/MockUSDC.sol";

contract USDCRaffleTest is Test {
    USDCRaffle public raffle;
    MockUSDC public usdc;
    MockVRFCoordinator public vrfCoordinator;

    address public alice = makeAddr("alice");
    address public bob = makeAddr("bob");
    address public carol = makeAddr("carol");

    uint256 public constant ENTRANCE_FEE = 3e6; // 3 USDC (6 decimals)
    uint256 public constant INTERVAL = 30; // seconds
    uint32 public constant CALLBACK_GAS_LIMIT = 500_000;
    bytes32 public constant GAS_LANE = 0x787d74caea10b2b357790d5b5247c2f63d1d91572a9846f780606e4d953677ae;
    uint256 public constant STARTING_USDC = 100e6; // 100 USDC

    event EnteredRaffle(address indexed player);

    function setUp() public {
        // Chainlink VRF v2.5 mock + funded subscription
        vrfCoordinator = new MockVRFCoordinator();
        uint256 subscriptionId = vrfCoordinator.createSubscription();
        vrfCoordinator.fundSubscription(subscriptionId, 1000 ether);

        usdc = new MockUSDC();
        raffle = new USDCRaffle(
            ENTRANCE_FEE, INTERVAL, address(vrfCoordinator), GAS_LANE, subscriptionId, CALLBACK_GAS_LIMIT, address(usdc)
        );
        vrfCoordinator.addConsumer(subscriptionId, address(raffle));

        usdc.mint(alice, STARTING_USDC);
        usdc.mint(bob, STARTING_USDC);
        usdc.mint(carol, STARTING_USDC);
    }

    function _enter(address player) internal {
        vm.startPrank(player);
        usdc.approve(address(raffle), ENTRANCE_FEE);
        raffle.enterRaffle();
        vm.stopPrank();
    }

    function testInitialState() public view {
        assertEq(raffle.getEntranceFee(), ENTRANCE_FEE);
        assertEq(raffle.getUsdcToken(), address(usdc));
        assertEq(uint256(raffle.getRaffleState()), uint256(USDCRaffle.RaffleState.OPEN));
        assertEq(raffle.getLengthOfPlayers(), 0);
    }

    function testEnterWithUsdcApproveAndTransferFrom() public {
        vm.startPrank(alice);
        usdc.approve(address(raffle), ENTRANCE_FEE);
        vm.expectEmit(true, false, false, false, address(raffle));
        emit EnteredRaffle(alice);
        raffle.enterRaffle();
        vm.stopPrank();

        assertEq(raffle.getPlayer(0), alice);
        assertEq(raffle.getLengthOfPlayers(), 1);
        assertEq(usdc.balanceOf(address(raffle)), ENTRANCE_FEE);
        assertEq(usdc.balanceOf(alice), STARTING_USDC - ENTRANCE_FEE);
    }

    function testEnterWithoutApproveReverts() public {
        vm.prank(alice);
        vm.expectRevert(MockUSDC.MockUSDC__InsufficientAllowance.selector);
        raffle.enterRaffle();
    }

    function testEnterWithInsufficientUsdcReverts() public {
        address broke = makeAddr("broke");
        vm.startPrank(broke);
        usdc.approve(address(raffle), ENTRANCE_FEE);
        vm.expectRevert(MockUSDC.MockUSDC__InsufficientBalance.selector);
        raffle.enterRaffle();
        vm.stopPrank();
    }

    function testCheckUpkeepFalseBeforeInterval() public {
        _enter(alice);
        (bool upkeepNeeded,) = raffle.checkUpkeep("");
        assertFalse(upkeepNeeded);
    }

    function testCheckUpkeepFalseWithNoPlayers() public {
        vm.warp(block.timestamp + INTERVAL + 1);
        (bool upkeepNeeded,) = raffle.checkUpkeep("");
        assertFalse(upkeepNeeded);
    }

    function testCheckUpkeepTrueAfterIntervalWithPlayers() public {
        _enter(alice);
        vm.warp(block.timestamp + INTERVAL + 1);
        (bool upkeepNeeded,) = raffle.checkUpkeep("");
        assertTrue(upkeepNeeded);
    }

    function testPerformUpkeepRevertsWhenNotNeeded() public {
        _enter(alice);
        // Interval has not passed yet: balance = 3 USDC, players = 1, state = OPEN (0)
        vm.expectRevert(
            abi.encodeWithSelector(USDCRaffle.Raffle__UpkeepNotNeeded.selector, ENTRANCE_FEE, 1, 0)
        );
        raffle.performUpkeep("");
    }

    function testPerformUpkeepSetsCalculatingAndEnterReverts() public {
        _enter(alice);
        vm.warp(block.timestamp + INTERVAL + 1);
        raffle.performUpkeep("");

        assertEq(uint256(raffle.getRaffleState()), uint256(USDCRaffle.RaffleState.CALCULATING));

        vm.startPrank(bob);
        usdc.approve(address(raffle), ENTRANCE_FEE);
        vm.expectRevert(USDCRaffle.Raffle__RaffleNotOpen.selector);
        raffle.enterRaffle();
        vm.stopPrank();
    }

    function testFullDrawPaysWinnerAndOpensNextRound() public {
        _enter(alice);
        _enter(bob);
        _enter(carol);
        assertEq(usdc.balanceOf(address(raffle)), ENTRANCE_FEE * 3); // 9 USDC prize pool

        vm.warp(block.timestamp + INTERVAL + 1);

        // Chainlink Automation triggers the draw; capture the VRF requestId
        vm.recordLogs();
        raffle.performUpkeep("");
        Vm.Log[] memory logs = vm.getRecordedLogs();
        uint256 requestId;
        bytes32 requestedTopic = keccak256("RequestedRaffleWinner(uint256)");
        for (uint256 i = 0; i < logs.length; i++) {
            if (logs[i].emitter == address(raffle) && logs[i].topics[0] == requestedTopic) {
                requestId = uint256(logs[i].topics[1]);
            }
        }
        assertGt(requestId, 0);

        // VRF fulfills with word 1 -> winner index 1 % 3 = 1 -> bob
        uint256[] memory words = new uint256[](1);
        words[0] = 1;
        vrfCoordinator.fulfillRandomWordsWithOverride(requestId, address(raffle), words);

        assertEq(raffle.getRecentWinner(), bob);
        // Bob: 100 - 3 (entry) + 9 (prize) = 106 USDC
        assertEq(usdc.balanceOf(bob), STARTING_USDC - ENTRANCE_FEE + ENTRANCE_FEE * 3);
        assertEq(usdc.balanceOf(alice), STARTING_USDC - ENTRANCE_FEE);
        assertEq(usdc.balanceOf(carol), STARTING_USDC - ENTRANCE_FEE);
        assertEq(usdc.balanceOf(address(raffle)), 0);

        // Round reset: players cleared, state OPEN, upkeep not needed yet
        assertEq(raffle.getLengthOfPlayers(), 0);
        assertEq(uint256(raffle.getRaffleState()), uint256(USDCRaffle.RaffleState.OPEN));
        (bool upkeepNeeded,) = raffle.checkUpkeep("");
        assertFalse(upkeepNeeded);

        // Next round accepts entries again
        _enter(alice);
        assertEq(raffle.getLengthOfPlayers(), 1);
        assertEq(raffle.getPlayer(0), alice);
    }
}
