// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Test} from "forge-std/Test.sol";
import {DSCEngine} from "../../src/DSCEngine.sol";
import {DecentralizedStableCoin} from "../../src/DecentralizedStableCoin.sol";
import {ERC20Mock} from "../mocks/ERC20Mock.sol";
import {MockV3Aggregator} from "../mocks/MockV3Aggregator.sol";
import {OracleLib} from "../../src/libraries/OracleLib.sol";

contract DSCEngineTest is Test {
    DSCEngine public dsce;
    DecentralizedStableCoin public dsc;
    ERC20Mock public weth;
    ERC20Mock public wbtc;
    MockV3Aggregator public ethUsdPriceFeed;
    MockV3Aggregator public btcUsdPriceFeed;

    address public user = makeAddr("user");
    address public liquidator = makeAddr("liquidator");

    uint256 public constant STARTING_BALANCE = 100 ether;
    uint256 public constant AMOUNT_COLLATERAL = 10 ether;
    uint256 public constant AMOUNT_TO_MINT = 100 ether;
    int256 public constant ETH_USD_PRICE = 2000e8;
    int256 public constant BTC_USD_PRICE = 1000e8;

    // Same signature as DSCEngine.CollateralDeposited. Declared here so the
    // event can be emitted for vm.expectEmit: events cannot be referenced
    // through the contract type the way custom errors can.
    event CollateralDeposited(address indexed user, address indexed token, uint256 indexed amount);

    function setUp() public {
        dsc = new DecentralizedStableCoin();
        weth = new ERC20Mock();
        wbtc = new ERC20Mock();
        ethUsdPriceFeed = new MockV3Aggregator(8, ETH_USD_PRICE);
        btcUsdPriceFeed = new MockV3Aggregator(8, BTC_USD_PRICE);

        address[] memory tokenAddresses = new address[](2);
        tokenAddresses[0] = address(weth);
        tokenAddresses[1] = address(wbtc);
        address[] memory priceFeedAddresses = new address[](2);
        priceFeedAddresses[0] = address(ethUsdPriceFeed);
        priceFeedAddresses[1] = address(btcUsdPriceFeed);

        dsce = new DSCEngine(tokenAddresses, priceFeedAddresses, address(dsc));
        dsc.transferOwnership(address(dsce));

        weth.mint(user, STARTING_BALANCE);
        wbtc.mint(user, STARTING_BALANCE);
        weth.mint(liquidator, STARTING_BALANCE);
        wbtc.mint(liquidator, STARTING_BALANCE);
    }

    modifier depositedCollateral() {
        vm.startPrank(user);
        weth.approve(address(dsce), AMOUNT_COLLATERAL);
        dsce.depositCollateral(address(weth), AMOUNT_COLLATERAL);
        vm.stopPrank();
        _;
    }

    modifier depositedCollateralAndMintedDsc() {
        vm.startPrank(user);
        weth.approve(address(dsce), AMOUNT_COLLATERAL);
        dsce.depositCollateralAndMintDsc(address(weth), AMOUNT_COLLATERAL, AMOUNT_TO_MINT);
        vm.stopPrank();
        _;
    }

    ///////////////////////
    // Constructor Tests //
    ///////////////////////

    function testConstructorRevertsIfTokenLengthDoesntMatchPriceFeedLength() public {
        address[] memory tokenAddresses = new address[](1);
        tokenAddresses[0] = address(weth);
        address[] memory priceFeedAddresses = new address[](2);
        priceFeedAddresses[0] = address(ethUsdPriceFeed);
        priceFeedAddresses[1] = address(btcUsdPriceFeed);

        vm.expectRevert(DSCEngine.DSCEngine__TokenAddressesAndPriceFeedAddressesAmountsDontMatch.selector);
        new DSCEngine(tokenAddresses, priceFeedAddresses, address(dsc));
    }

    ///////////////////
    // Price Tests   //
    ///////////////////

    function testGetUsdValue() public view {
        uint256 ethAmount = 15e18;
        // 15 ETH * $2000 = $30,000
        uint256 expectedUsd = 30000e18;
        uint256 actualUsd = dsce.getUsdValue(address(weth), ethAmount);
        assertEq(actualUsd, expectedUsd);
    }

    function testGetTokenAmountFromUsd() public view {
        uint256 usdAmount = 100 ether;
        // $100 / $2000 = 0.05 ETH
        uint256 expectedWeth = 0.05 ether;
        uint256 actualWeth = dsce.getTokenAmountFromUsd(address(weth), usdAmount);
        assertEq(actualWeth, expectedWeth);
    }

    function testStalePriceWithZeroUpdatedAtReverts() public {
        ethUsdPriceFeed.updateRoundData(1, ETH_USD_PRICE, 0, 0);
        vm.expectRevert(OracleLib.OracleLib__StalePrice.selector);
        dsce.getUsdValue(address(weth), 1 ether);
    }

    function testStalePriceWithOldTimestampReverts() public {
        vm.warp(100000);
        ethUsdPriceFeed.updateRoundData(
            2, ETH_USD_PRICE, block.timestamp - 4 hours, block.timestamp - 4 hours
        );
        vm.expectRevert(OracleLib.OracleLib__StalePrice.selector);
        dsce.getUsdValue(address(weth), 1 ether);
    }

    //////////////////////////////
    // depositCollateral Tests  //
    //////////////////////////////

    function testRevertsIfCollateralZero() public {
        vm.startPrank(user);
        weth.approve(address(dsce), AMOUNT_COLLATERAL);
        vm.expectRevert(DSCEngine.DSCEngine__NeedsMoreThanZero.selector);
        dsce.depositCollateral(address(weth), 0);
        vm.stopPrank();
    }

    function testRevertsWithUnapprovedCollateral() public {
        ERC20Mock ranToken = new ERC20Mock();
        vm.startPrank(user);
        vm.expectRevert(
            abi.encodeWithSelector(DSCEngine.DSCEngine__TokenNotAllowed.selector, address(ranToken))
        );
        dsce.depositCollateral(address(ranToken), AMOUNT_COLLATERAL);
        vm.stopPrank();
    }

    function testCanDepositCollateralAndGetAccountInfo() public depositedCollateral {
        (uint256 totalDscMinted, uint256 collateralValueInUsd) = dsce.getAccountInformation(user);
        uint256 expectedCollateralValue = dsce.getUsdValue(address(weth), AMOUNT_COLLATERAL);
        assertEq(totalDscMinted, 0);
        assertEq(collateralValueInUsd, expectedCollateralValue);
        assertEq(dsce.getCollateralBalanceOfUser(user, address(weth)), AMOUNT_COLLATERAL);
    }

    function testCanDepositWbtcCollateral() public {
        vm.startPrank(user);
        wbtc.approve(address(dsce), AMOUNT_COLLATERAL);
        dsce.depositCollateral(address(wbtc), AMOUNT_COLLATERAL);
        vm.stopPrank();
        // 10 WBTC * $1000 = $10,000
        (, uint256 collateralValueInUsd) = dsce.getAccountInformation(user);
        assertEq(collateralValueInUsd, 10000e18);
    }

    function testDepositCollateralEmitsEvent() public {
        vm.startPrank(user);
        // Approve FIRST: approve() emits an ERC20 Approval event, and
        // vm.expectEmit only matches the next event, so the approval must
        // happen before the expectation is set.
        weth.approve(address(dsce), AMOUNT_COLLATERAL);
        vm.expectEmit(true, true, true, true, address(dsce));
        emit CollateralDeposited(user, address(weth), AMOUNT_COLLATERAL);
        dsce.depositCollateral(address(weth), AMOUNT_COLLATERAL);
        vm.stopPrank();
    }

    ///////////////////
    // mintDsc Tests //
    ///////////////////

    function testCanDepositCollateralAndMintDsc() public depositedCollateralAndMintedDsc {
        assertEq(dsc.balanceOf(user), AMOUNT_TO_MINT);
        assertEq(dsce.getCollateralBalanceOfUser(user, address(weth)), AMOUNT_COLLATERAL);
        (uint256 totalDscMinted,) = dsce.getAccountInformation(user);
        assertEq(totalDscMinted, AMOUNT_TO_MINT);
    }

    function testMintDscRevertsIfHealthFactorBroken() public {
        vm.startPrank(user);
        weth.approve(address(dsce), 1 ether);
        dsce.depositCollateral(address(weth), 1 ether);
        // 1 ETH = $2000 collateral, minting 2000 DSC gives health factor 0.5e18
        vm.expectRevert(
            abi.encodeWithSelector(DSCEngine.DSCEngine__BreaksHealthFactor.selector, 5e17)
        );
        dsce.mintDsc(2000 ether);
        vm.stopPrank();
    }

    ///////////////////
    // burnDsc Tests //
    ///////////////////

    function testBurnDsc() public depositedCollateralAndMintedDsc {
        vm.startPrank(user);
        dsc.approve(address(dsce), AMOUNT_TO_MINT);
        dsce.burnDsc(AMOUNT_TO_MINT);
        vm.stopPrank();
        assertEq(dsc.balanceOf(user), 0);
        (uint256 totalDscMinted,) = dsce.getAccountInformation(user);
        assertEq(totalDscMinted, 0);
    }

    //////////////////////////////
    // redeemCollateral Tests   //
    //////////////////////////////

    function testRedeemCollateral() public depositedCollateral {
        vm.startPrank(user);
        dsce.redeemCollateral(address(weth), AMOUNT_COLLATERAL);
        vm.stopPrank();
        assertEq(dsce.getCollateralBalanceOfUser(user, address(weth)), 0);
        assertEq(weth.balanceOf(user), STARTING_BALANCE);
    }

    function testRedeemCollateralForDsc() public depositedCollateralAndMintedDsc {
        vm.startPrank(user);
        dsc.approve(address(dsce), AMOUNT_TO_MINT);
        dsce.redeemCollateralForDsc(address(weth), AMOUNT_COLLATERAL, AMOUNT_TO_MINT);
        vm.stopPrank();
        assertEq(dsce.getCollateralBalanceOfUser(user, address(weth)), 0);
        assertEq(dsc.balanceOf(user), 0);
        assertEq(weth.balanceOf(user), STARTING_BALANCE);
    }

    function testRedeemCollateralRevertsIfHealthFactorBroken() public depositedCollateralAndMintedDsc {
        vm.startPrank(user);
        vm.expectRevert(
            abi.encodeWithSelector(DSCEngine.DSCEngine__BreaksHealthFactor.selector, 0)
        );
        dsce.redeemCollateral(address(weth), AMOUNT_COLLATERAL);
        vm.stopPrank();
    }

    //////////////////////////
    // Health Factor Tests  //
    //////////////////////////

    function testHealthFactor() public view {
        // $20,000 collateral, 100 DSC minted -> health factor 100
        uint256 healthFactor = dsce.calculateHealthFactor(AMOUNT_TO_MINT, 20000 ether);
        assertEq(healthFactor, 100 ether);
    }

    function testGetHealthFactor() public depositedCollateralAndMintedDsc {
        uint256 healthFactor = dsce.getHealthFactor(user);
        assertEq(healthFactor, 100 ether);
    }

    /////////////////////////
    // Liquidation Tests   //
    /////////////////////////

    function testLiquidationRevertsIfHealthFactorOk() public depositedCollateralAndMintedDsc {
        vm.prank(liquidator);
        vm.expectRevert(DSCEngine.DSCEngine__HealthFactorOk.selector);
        dsce.liquidate(address(weth), user, AMOUNT_TO_MINT);
    }

    function testLiquidation() public {
        // Liquidator sets up a healthy position first (at $2000 ETH).
        // They deposit 20 ETH (not 10): after the crash to $18 their
        // collateral is worth $360, adjusted for the 50% threshold $180,
        // so their health factor is 1.8e18 and liquidate()'s final
        // health-factor check on msg.sender passes.
        vm.startPrank(liquidator);
        weth.approve(address(dsce), 20 ether);
        dsce.depositCollateralAndMintDsc(address(weth), 20 ether, AMOUNT_TO_MINT);
        vm.stopPrank();

        // User sets up the same position
        vm.startPrank(user);
        weth.approve(address(dsce), AMOUNT_COLLATERAL);
        dsce.depositCollateralAndMintDsc(address(weth), AMOUNT_COLLATERAL, AMOUNT_TO_MINT);
        vm.stopPrank();

        // ETH price crashes to $18 -> user health factor drops below 1
        ethUsdPriceFeed.updateAnswer(18e8);
        uint256 userHealthFactor = dsce.getHealthFactor(user);
        assertLt(userHealthFactor, dsce.getMinHealthFactor());

        // Liquidator covers the full 100 DSC debt
        vm.startPrank(liquidator);
        dsc.approve(address(dsce), AMOUNT_TO_MINT);
        dsce.liquidate(address(weth), user, AMOUNT_TO_MINT);
        vm.stopPrank();

        // User debt is fully covered
        (uint256 totalDscMinted,) = dsce.getAccountInformation(user);
        assertEq(totalDscMinted, 0);
        // Liquidator got 100 DSC worth of WETH + 10% bonus at $18:
        // 100e18 * 1e18 / (18e8 * 1e10) = 5555555555555555555, bonus 555555555555555555
        // total 6111111111111111110, so liquidator WETH = 80 ether + that
        // (100 starting - 20 deposited + seized)
        assertEq(weth.balanceOf(liquidator), 86111111111111111110);
        assertEq(dsc.balanceOf(liquidator), 0);
    }

    function testPartialLiquidation() public {
        // Liquidator deposits 20 ETH so their health factor stays 1.8e18
        // after the crash to $18 (with 10 ETH it would be 0.9e18 and
        // liquidate() would revert on the liquidator's health factor).
        vm.startPrank(liquidator);
        weth.approve(address(dsce), 20 ether);
        dsce.depositCollateralAndMintDsc(address(weth), 20 ether, AMOUNT_TO_MINT);
        vm.stopPrank();

        vm.startPrank(user);
        weth.approve(address(dsce), AMOUNT_COLLATERAL);
        dsce.depositCollateralAndMintDsc(address(weth), AMOUNT_COLLATERAL, AMOUNT_TO_MINT);
        vm.stopPrank();

        ethUsdPriceFeed.updateAnswer(18e8);

        // Liquidator covers only half the debt (50 DSC)
        vm.startPrank(liquidator);
        dsc.approve(address(dsce), 50 ether);
        dsce.liquidate(address(weth), user, 50 ether);
        vm.stopPrank();

        (uint256 totalDscMinted,) = dsce.getAccountInformation(user);
        assertEq(totalDscMinted, 50 ether);
        // 50 DSC of WETH at $18 = 2777777777777777777, bonus 277777777777777777
        // total taken 3055555555555555554, user keeps 6944444444444444446
        assertEq(dsce.getCollateralBalanceOfUser(user, address(weth)), 6944444444444444446);
        // User health factor improved to 1.25e18
        assertEq(dsce.getHealthFactor(user), 1250000000000000000);
    }

    //////////////////
    // Getter Tests //
    //////////////////

    function testGetDscAndPriceFeedGetters() public view {
        assertEq(dsce.getDsc(), address(dsc));
        assertEq(dsce.getCollateralTokenPriceFeed(address(weth)), address(ethUsdPriceFeed));
        assertEq(dsce.getCollateralTokenPriceFeed(address(wbtc)), address(btcUsdPriceFeed));
        address[] memory tokens = dsce.getCollateralTokens();
        assertEq(tokens.length, 2);
        assertEq(tokens[0], address(weth));
        assertEq(tokens[1], address(wbtc));
        assertEq(dsce.getLiquidationThreshold(), 50);
        assertEq(dsce.getLiquidationBonus(), 10);
        assertEq(dsce.getMinHealthFactor(), 1e18);
    }
}
