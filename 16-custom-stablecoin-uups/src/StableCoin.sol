// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

/// @title StableCoin (CSC)
/// @notice The dollar-targeting token. Only the owner (the engine proxy)
///         can mint or burn, so CSC can only be created against collateral.
contract StableCoin is ERC20, Ownable {
    error StableCoin__AmountMustBeMoreThanZero();
    error StableCoin__NotZeroAddress();

    constructor() ERC20("CustomStableCoin", "CSC") Ownable(msg.sender) {}

    /// @notice Create new CSC. Only callable by the engine (owner).
    function mint(address to, uint256 amount) external onlyOwner returns (bool) {
        if (to == address(0)) {
            revert StableCoin__NotZeroAddress();
        }
        if (amount == 0) {
            revert StableCoin__AmountMustBeMoreThanZero();
        }
        _mint(to, amount);
        return true;
    }

    /// @notice Burn CSC held by the caller (the engine). Only callable by the engine.
    function burn(uint256 amount) external onlyOwner {
        if (amount == 0) {
            revert StableCoin__AmountMustBeMoreThanZero();
        }
        _burn(msg.sender, amount);
    }
}
