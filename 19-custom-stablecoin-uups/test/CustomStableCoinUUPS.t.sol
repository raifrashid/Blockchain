// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import {StableCoin} from "../src/StableCoin.sol";
import {EngineV1} from "../src/EngineV1.sol";
import {EngineV2} from "../src/EngineV2.sol";
import {MockV3Aggregator} from "./mocks/MockV3Aggregator.sol";
import {ERC20Mock} from "./mocks/ERC20Mock.sol";

contract CustomStableCoinUUPSTest is Test {
    StableCoin public stableCoin;
    ERC20Mock public collateral;
    MockV3Aggregator public priceFeed;
    EngineV1 public engine; // proxy, viewed through the V1 interface
    address public proxy;

    address public owner = makeAddr("owner");
    address public user = makeAddr("user");
    address public treasury = makeAddr("treasury");

    uint256 public constant COLLATERAL_PRICE = 2000e8; // $2,000, 8 decimals
    uint256 public constant MINT_FEE = 1e18; // flat $1

    function setUp() public {
        collateral = new ERC20Mock();
        priceFeed = new MockV3Aggregator(8, int256(COLLATERAL_PRICE));
        stableCoin = new StableCoin();

        EngineV1 implementation = new EngineV1();
        bytes memory initData =
            abi.encodeCall(EngineV1.initialize, (address(stableCoin), address(collateral), address(priceFeed), owner));
        proxy = address(new ERC1967Proxy(address(implementation), initData));
        engine = EngineV1(proxy);

        // The engine proxy must own the token so it can mint/burn.
        stableCoin.transferOwnership(proxy);

        collateral.mint(user, 10 ether);
    }

    /// @dev User deposits 1 ether of collateral ($2,000) and mints 100 CSC.
    function _openPosition() internal {
        vm.startPrank(user);
        collateral.approve(proxy, 1 ether);
        engine.depositCollateral(1 ether);
        engine.mint(100 ether);
        vm.stopPrank();
    }

    /// @dev Owner upgrades the proxy to EngineV2 and sets the $1 fee.
    function _upgradeToV2() internal returns (EngineV2) {
        EngineV2 implementationV2 = new EngineV2();
        vm.prank(owner);
        engine.upgradeToAndCall(
            address(implementationV2), abi.encodeCall(EngineV2.reinitialize, (treasury, MINT_FEE))
        );
        return EngineV2(proxy);
    }

    function testV1MintIsFeeFree() public {
        _openPosition();

        assertEq(engine.collateralDeposited(user), 1 ether);
        assertEq(engine.getCollateralValue(user), 2000 ether); // $2,000
        assertEq(engine.debtMinted(user), 100 ether);
        assertEq(stableCoin.balanceOf(user), 100 ether); // full amount, no fee
        assertEq(stableCoin.balanceOf(treasury), 0);
        // Health factor = ($2,000 * 50%) / $100 = 10
        assertEq(engine.getHealthFactor(user), 10 ether);
    }

    function testUpgradePreservesProxyCollateralAndDebt() public {
        _openPosition();
        uint256 healthFactorBefore = engine.getHealthFactor(user);

        EngineV2 engineV2 = _upgradeToV2();

        // Same proxy address, now running V2 code.
        assertEq(address(engineV2), proxy);
        assertEq(engineV2.treasury(), treasury);
        assertEq(engineV2.mintFee(), MINT_FEE);

        // Position is untouched by the upgrade.
        assertEq(engineV2.collateralDeposited(user), 1 ether);
        assertEq(engineV2.debtMinted(user), 100 ether);
        assertEq(engineV2.getHealthFactor(user), healthFactorBefore);
        assertEq(stableCoin.balanceOf(user), 100 ether);
    }

    function testV2MintChargesOneDollarFeeToTreasury() public {
        _openPosition();
        EngineV2 engineV2 = _upgradeToV2();

        vm.prank(user);
        engineV2.mint(50 ether);

        // User receives 50 - 1 = 49 more (100 + 49 = 149),
        // treasury receives exactly $1, debt grows by the full 50.
        assertEq(stableCoin.balanceOf(user), 149 ether);
        assertEq(stableCoin.balanceOf(treasury), 1 ether);
        assertEq(engineV2.debtMinted(user), 150 ether);
        assertEq(engineV2.collateralDeposited(user), 1 ether);
    }

    function testNonOwnerCannotUpgrade() public {
        _openPosition();
        EngineV2 implementationV2 = new EngineV2();

        vm.prank(user);
        vm.expectRevert();
        engine.upgradeToAndCall(
            address(implementationV2), abi.encodeCall(EngineV2.reinitialize, (treasury, MINT_FEE))
        );
    }

    function testV1MintBreakingHealthFactorReverts() public {
        vm.startPrank(user);
        collateral.approve(proxy, 1 ether);
        engine.depositCollateral(1 ether); // $2,000 collateral -> max $1,000 debt
        vm.expectRevert();
        engine.mint(1001 ether);
        vm.stopPrank();
    }

    function testV2MintBreakingHealthFactorReverts() public {
        _openPosition(); // debt 100 against $2,000 collateral
        EngineV2 engineV2 = _upgradeToV2();

        vm.prank(user);
        vm.expectRevert();
        engineV2.mint(901 ether); // 100 + 901 = 1001 > $1,000 max
    }

    function testBurnAndRedeemAfterUpgrade() public {
        _openPosition();
        EngineV2 engineV2 = _upgradeToV2();

        vm.startPrank(user);
        stableCoin.approve(proxy, 40 ether);
        engineV2.burn(40 ether); // debt 100 -> 60
        engineV2.redeemCollateral(0.1 ether); // collateral 1 -> 0.9 ether
        vm.stopPrank();

        assertEq(engineV2.debtMinted(user), 60 ether);
        assertEq(engineV2.collateralDeposited(user), 0.9 ether);
        assertEq(stableCoin.balanceOf(user), 60 ether);
        assertEq(collateral.balanceOf(user), 9.1 ether); // 10 - 1 deposited + 0.1 back
    }
}
