// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {AggregatorV3Interface} from "@chainlink/contracts/src/v0.8/shared/interfaces/AggregatorV3Interface.sol";
import {FundMe, FundMe__NotOwner} from "../src/FundMe.sol";
import {PriceConverter} from "../src/PriceConverter.sol";
import {MockV3Aggregator} from "./mocks/MockV3Aggregator.sol";

contract FundMeTest is Test {
    FundMe public fundMe;
    MockV3Aggregator public mockPriceFeed;

    address public owner = makeAddr("owner");
    address public alice = makeAddr("alice");
    address public bob = makeAddr("bob");

    // FundMe's constructor hardcodes the Sepolia ETH/USD feed address,
    // so the mock's bytecode is etched onto that address for local tests.
    address public constant SEPOLIA_ETH_USD_FEED = 0x694AA1769357215DE4FAC081bf1f309aDC325306;

    int256 public constant ETH_PRICE = 2000e8; // $2,000 with 8 decimals
    uint256 public constant SEND_VALUE = 0.01 ether; // $20 at $2,000/ETH

    function setUp() public {
        mockPriceFeed = new MockV3Aggregator(8, ETH_PRICE);
        vm.etch(SEPOLIA_ETH_USD_FEED, address(mockPriceFeed).code);

        vm.prank(owner);
        fundMe = new FundMe();

        vm.deal(alice, 10 ether);
        vm.deal(bob, 10 ether);
    }

    function testMinimumUsdIsFiveDollars() public view {
        assertEq(fundMe.MINIMUM_USD(), 5e18);
    }

    function testOwnerIsDeployer() public view {
        assertEq(fundMe.getOwner(), owner);
    }

    function testPriceConverterReturnsUsdValue() public view {
        // 1 ETH at $2,000 = $2,000 (18 decimals)
        uint256 usdValue = PriceConverter.getConversionRate(1 ether, AggregatorV3Interface(address(mockPriceFeed)));
        assertEq(usdValue, 2000e18);
    }

    function testFundBelowMinimumReverts() public {
        // 0.001 ETH at $2,000 = $2, below the $5 minimum
        vm.prank(alice);
        vm.expectRevert(bytes("You need to spend more ETH!"));
        fundMe.fund{value: 0.001 ether}();
    }

    function testFundExactlyMinimumSucceeds() public {
        // 0.0025 ETH at $2,000 = exactly $5
        vm.prank(alice);
        fundMe.fund{value: 0.0025 ether}();
        assertEq(fundMe.getAddressToAmountFunded(alice), 0.0025 ether);
    }

    function testFundRecordsAmountAndFunder() public {
        vm.prank(alice);
        fundMe.fund{value: SEND_VALUE}();

        assertEq(fundMe.getAddressToAmountFunded(alice), SEND_VALUE);
        assertEq(fundMe.getFunder(0), alice);
        assertEq(address(fundMe).balance, SEND_VALUE);
    }

    function testFundAccumulatesForSameFunder() public {
        vm.startPrank(alice);
        fundMe.fund{value: SEND_VALUE}();
        fundMe.fund{value: SEND_VALUE}();
        vm.stopPrank();

        assertEq(fundMe.getAddressToAmountFunded(alice), SEND_VALUE * 2);
    }

    function testMultipleFundersRecorded() public {
        vm.prank(alice);
        fundMe.fund{value: SEND_VALUE}();
        vm.prank(bob);
        fundMe.fund{value: 0.02 ether}();

        assertEq(fundMe.getAddressToAmountFunded(alice), SEND_VALUE);
        assertEq(fundMe.getAddressToAmountFunded(bob), 0.02 ether);
        assertEq(fundMe.getFunder(0), alice);
        assertEq(fundMe.getFunder(1), bob);
    }

    function testNonOwnerCannotWithdraw() public {
        vm.prank(alice);
        fundMe.fund{value: SEND_VALUE}();

        vm.prank(alice);
        vm.expectRevert(FundMe__NotOwner.selector);
        fundMe.withdraw();
    }

    function testOwnerWithdrawDrainsBalanceAndResetsFunders() public {
        vm.prank(alice);
        fundMe.fund{value: SEND_VALUE}();
        vm.prank(bob);
        fundMe.fund{value: 0.02 ether}();

        uint256 ownerBalanceBefore = owner.balance;

        vm.prank(owner);
        fundMe.withdraw();

        assertEq(address(fundMe).balance, 0);
        assertEq(owner.balance, ownerBalanceBefore + SEND_VALUE + 0.02 ether);
        assertEq(fundMe.getAddressToAmountFunded(alice), 0);
        assertEq(fundMe.getAddressToAmountFunded(bob), 0);
        // Funders array was cleared, so index 0 is now out of bounds
        vm.expectRevert();
        fundMe.getFunder(0);
    }
}
