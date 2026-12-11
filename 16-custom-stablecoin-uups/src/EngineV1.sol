// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Initializable} from "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import {UUPSUpgradeable} from "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import {OwnableUpgradeable} from "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {AggregatorV3Interface} from "@chainlink/contracts/src/v0.8/shared/interfaces/AggregatorV3Interface.sol";
import {StableCoin} from "./StableCoin.sol";

/// @title EngineV1
/// @notice Collateral-backed stablecoin engine (V1: fee-free minting).
///         Deployed behind a UUPS proxy; V2 later adds a flat $1 mint fee.
/// @dev Health factor = (collateral USD value * 50%) / debt. Must stay >= 1e18,
///      i.e. positions are at least 200% over-collateralized.
contract EngineV1 is Initializable, UUPSUpgradeable, OwnableUpgradeable {
    error Engine__NeedsMoreThanZero();
    error Engine__TransferFailed();
    error Engine__BreaksHealthFactor(uint256 healthFactor);
    error Engine__BurnAmountExceedsDebt();
    error Engine__RedeemAmountExceedsCollateral();
    error Engine__InvalidPrice();

    uint256 public constant LIQUIDATION_THRESHOLD = 50; // 200% over-collateralized
    uint256 public constant LIQUIDATION_PRECISION = 100;
    uint256 public constant MIN_HEALTH_FACTOR = 1e18;
    uint256 public constant PRECISION = 1e18;
    uint256 public constant ADDITIONAL_FEED_PRECISION = 1e10; // feed has 8 decimals

    StableCoin public stableCoin;
    IERC20 public collateralToken;
    AggregatorV3Interface public priceFeed;

    mapping(address user => uint256 amount) public collateralDeposited;
    mapping(address user => uint256 amount) public debtMinted;

    event CollateralDeposited(address indexed user, uint256 amount);
    event CollateralRedeemed(address indexed user, uint256 amount);
    event Minted(address indexed user, uint256 amount);
    event Burned(address indexed user, uint256 amount);

    modifier moreThanZero(uint256 amount) {
        if (amount == 0) {
            revert Engine__NeedsMoreThanZero();
        }
        _;
    }

    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }

    function initialize(address stableCoinAddress, address collateralTokenAddress, address priceFeedAddress, address owner)
        external
        initializer
    {
        __Ownable_init(owner);
        __UUPSUpgradeable_init();
        stableCoin = StableCoin(stableCoinAddress);
        collateralToken = IERC20(collateralTokenAddress);
        priceFeed = AggregatorV3Interface(priceFeedAddress);
    }

    /// @notice Deposit collateral. Caller must approve this contract first.
    function depositCollateral(uint256 amount) external moreThanZero(amount) {
        collateralDeposited[msg.sender] += amount;
        emit CollateralDeposited(msg.sender, amount);
        bool success = collateralToken.transferFrom(msg.sender, address(this), amount);
        if (!success) {
            revert Engine__TransferFailed();
        }
    }

    /// @notice Mint CSC against deposited collateral. V1 charges NO fee.
    /// @dev Virtual so EngineV2 can override it to charge the $1 mint fee.
    function mint(uint256 amount) public virtual moreThanZero(amount) {
        _recordDebtAndCheckHealthFactor(msg.sender, amount);
        stableCoin.mint(msg.sender, amount);
        emit Minted(msg.sender, amount);
    }

    /// @notice Burn CSC to repay debt. Caller must approve this contract first.
    function burn(uint256 amount) external moreThanZero(amount) {
        if (amount > debtMinted[msg.sender]) {
            revert Engine__BurnAmountExceedsDebt();
        }
        debtMinted[msg.sender] -= amount;
        bool success = stableCoin.transferFrom(msg.sender, address(this), amount);
        if (!success) {
            revert Engine__TransferFailed();
        }
        stableCoin.burn(amount);
        emit Burned(msg.sender, amount);
    }

    /// @notice Withdraw collateral, as long as the health factor stays >= 1.
    function redeemCollateral(uint256 amount) external moreThanZero(amount) {
        if (amount > collateralDeposited[msg.sender]) {
            revert Engine__RedeemAmountExceedsCollateral();
        }
        collateralDeposited[msg.sender] -= amount;
        _revertIfHealthFactorIsBroken(msg.sender);
        emit CollateralRedeemed(msg.sender, amount);
        bool success = collateralToken.transfer(msg.sender, amount);
        if (!success) {
            revert Engine__TransferFailed();
        }
    }

    /// @notice USD value (18 decimals) of a user's deposited collateral.
    function getCollateralValue(address user) public view returns (uint256) {
        (, int256 price,,,) = priceFeed.latestRoundData();
        if (price <= 0) {
            revert Engine__InvalidPrice();
        }
        // collateral amount (18 dec) * price (8 dec -> 18 dec) / 1e18
        return (collateralDeposited[user] * (uint256(price) * ADDITIONAL_FEED_PRECISION)) / PRECISION;
    }

    /// @notice Health factor scaled by 1e18. >= 1e18 is safe.
    function getHealthFactor(address user) public view returns (uint256) {
        uint256 debt = debtMinted[user];
        if (debt == 0) {
            return type(uint256).max;
        }
        uint256 collateralAdjustedForThreshold =
            (getCollateralValue(user) * LIQUIDATION_THRESHOLD) / LIQUIDATION_PRECISION;
        return (collateralAdjustedForThreshold * PRECISION) / debt;
    }

    /// @dev Records new debt, then reverts if it breaks the health factor.
    ///      Shared by V1 mint and the V2 fee-charging mint.
    function _recordDebtAndCheckHealthFactor(address user, uint256 amount) internal {
        debtMinted[user] += amount;
        _revertIfHealthFactorIsBroken(user);
    }

    function _revertIfHealthFactorIsBroken(address user) internal view {
        uint256 healthFactor = getHealthFactor(user);
        if (healthFactor < MIN_HEALTH_FACTOR) {
            revert Engine__BreaksHealthFactor(healthFactor);
        }
    }

    function _authorizeUpgrade(address newImplementation) internal override onlyOwner {}
}
