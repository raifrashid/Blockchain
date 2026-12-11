// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {EngineV1} from "./EngineV1.sol";

/// @title EngineV2
/// @notice Upgrade of EngineV1 that introduces a flat minting fee ($1 = 1e18 CSC).
/// @dev Inherits EngineV1 so the storage layout is preserved: existing collateral
///      and debt positions survive the upgrade untouched. New state variables are
///      appended after V1's variables.
contract EngineV2 is EngineV1 {
    error EngineV2__FeeExceedsMintAmount();

    /// @notice Where the mint fee is sent.
    address public treasury;
    /// @notice Flat fee charged per successful mint (1e18 = $1).
    uint256 public mintFee;

    event MintFeeCharged(address indexed user, address indexed treasury, uint256 fee);

    /// @notice Called once, atomically with the upgrade via upgradeToAndCall.
    function reinitialize(address treasuryAddress, uint256 mintFeeAmount) external reinitializer(2) onlyOwner {
        treasury = treasuryAddress;
        mintFee = mintFeeAmount;
    }

    /// @notice Mint CSC, charging the flat fee to the treasury.
    /// @dev Debt recorded is the full `amount`; the user receives
    ///      `amount - mintFee` and the treasury receives `mintFee`.
    function mint(uint256 amount) public override moreThanZero(amount) {
        if (amount <= mintFee) {
            revert EngineV2__FeeExceedsMintAmount();
        }
        _recordDebtAndCheckHealthFactor(msg.sender, amount);
        stableCoin.mint(msg.sender, amount - mintFee);
        if (mintFee > 0) {
            stableCoin.mint(treasury, mintFee);
            emit MintFeeCharged(msg.sender, treasury, mintFee);
        }
        emit Minted(msg.sender, amount);
    }
}
