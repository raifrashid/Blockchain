// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

/// @notice Simple ERC20 used both as the bridged test token (BTT) and as a
///         local LINK stand-in for paying CCIP fees in tests.
contract BridgeToken is ERC20 {
    constructor(string memory name_, string memory symbol_) ERC20(name_, symbol_) {}

    /// @notice Public mint for local testing only.
    function mint(address to, uint256 amount) public {
        _mint(to, amount);
    }
}
