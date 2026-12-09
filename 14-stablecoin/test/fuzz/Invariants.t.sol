// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Test} from "forge-std/Test.sol";
import {StdInvariant} from "forge-std/StdInvariant.sol";
import {DSCEngine} from "../../src/DSCEngine.sol";
import {DecentralizedStableCoin} from "../../src/DecentralizedStableCoin.sol";
import {ERC20Mock} from "../mocks/ERC20Mock.sol";
import {MockV3Aggregator} from "../mocks/MockV3Aggregator.sol";

contract Handler is Test {
    DSCEngine public dsce;
    DecentralizedStableCoin public dsc;
    ERC20Mock public weth;

    address public user = makeAddr("handlerUser");

    uint256 public constant MAX_DEPOSIT_SIZE = type(uint96).max;

    constructor(DSCEngine _dsce, DecentralizedStableCoin _dsc, ERC20Mock _weth) {
        dsce = _dsce;
        dsc = _dsc;
        weth = _weth;
    }

    function depositCollateral(uint256 amountCollateral) public {
        amountCollateral = bound(amountCollateral, 1, MAX_DEPOSIT_SIZE);
        vm.startPrank(user);
        weth.mint(user, amountCollateral);
        weth.approve(address(dsce), amountCollateral);
        dsce.depositCollateral(address(weth), amountCollateral);
        vm.stopPrank();
    }

    function mintDsc(uint256 amountDsc) public {
        (uint256 totalDscMinted, uint256 collateralValueInUsd) = dsce.getAccountInformation(user);
        // Only mint up to half the collateral value, so the health factor stays >= 1
        uint256 maxDscToMint = collateralValueInUsd / 2;
        if (maxDscToMint <= totalDscMinted) {
            return;
        }
        maxDscToMint = maxDscToMint - totalDscMinted;
        amountDsc = bound(amountDsc, 1, maxDscToMint);
        vm.startPrank(user);
        dsce.mintDsc(amountDsc);
        vm.stopPrank();
    }

    function redeemCollateral(uint256 amountCollateral) public {
        uint256 collateralBalance = dsce.getCollateralBalanceOfUser(user, address(weth));
        if (collateralBalance == 0) {
            return;
        }
        amountCollateral = bound(amountCollateral, 1, collateralBalance);
        vm.startPrank(user);
        // A redeem that would break the health factor reverts in the engine;
        // that is expected behaviour, so ignore the revert here.
        try dsce.redeemCollateral(address(weth), amountCollateral) {} catch {}
        vm.stopPrank();
    }
}

contract Invariants is StdInvariant, Test {
    DSCEngine public dsce;
    DecentralizedStableCoin public dsc;
    ERC20Mock public weth;
    ERC20Mock public wbtc;
    MockV3Aggregator public ethUsdPriceFeed;
    MockV3Aggregator public btcUsdPriceFeed;
    Handler public handler;

    function setUp() public {
        dsc = new DecentralizedStableCoin();
        weth = new ERC20Mock();
        wbtc = new ERC20Mock();
        ethUsdPriceFeed = new MockV3Aggregator(8, 2000e8);
        btcUsdPriceFeed = new MockV3Aggregator(8, 1000e8);

        address[] memory tokenAddresses = new address[](2);
        tokenAddresses[0] = address(weth);
        tokenAddresses[1] = address(wbtc);
        address[] memory priceFeedAddresses = new address[](2);
        priceFeedAddresses[0] = address(ethUsdPriceFeed);
        priceFeedAddresses[1] = address(btcUsdPriceFeed);

        dsce = new DSCEngine(tokenAddresses, priceFeedAddresses, address(dsc));
        dsc.transferOwnership(address(dsce));

        handler = new Handler(dsce, dsc, weth);
        targetContract(address(handler));
    }

    function invariant_protocolMustHaveMoreValueThanTotalSupply() public view {
        uint256 totalSupply = dsc.totalSupply();
        uint256 wethDeposited = weth.balanceOf(address(dsce));
        uint256 wbtcDeposited = wbtc.balanceOf(address(dsce));
        uint256 wethValue = dsce.getUsdValue(address(weth), wethDeposited);
        uint256 wbtcValue = dsce.getUsdValue(address(wbtc), wbtcDeposited);
        assertGe(wethValue + wbtcValue, totalSupply);
    }

    function invariant_userHealthFactorNeverBelowMinimum() public view {
        uint256 healthFactor = dsce.getHealthFactor(handler.user());
        assertGe(healthFactor, dsce.getMinHealthFactor());
    }
}
