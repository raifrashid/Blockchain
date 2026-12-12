// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

/// @title BridgeToken
/// @notice ERC20 token used on both sides of the custom bridge.
/// @dev Only the configured bridge contract may mint or burn. The owner sets
///      that bridge after deployment, which avoids a constructor dependency
///      cycle between the token and its bridge.
contract BridgeToken is ERC20, Ownable {
    uint256 public constant INITIAL_SUPPLY = 1_000_000 ether;

    address public bridge;

    event BridgeSet(address indexed bridge);

    error BridgeToken__NotBridge();
    error BridgeToken__ZeroAddress();

    modifier onlyBridge() {
        if (msg.sender != bridge) revert BridgeToken__NotBridge();
        _;
    }

    constructor(string memory name_, string memory symbol_) ERC20(name_, symbol_) Ownable(msg.sender) {
        _mint(msg.sender, INITIAL_SUPPLY);
    }

    /// @notice Set the only contract allowed to mint and burn this token.
    function setBridge(address bridge_) external onlyOwner {
        if (bridge_ == address(0)) revert BridgeToken__ZeroAddress();
        bridge = bridge_;
        emit BridgeSet(bridge_);
    }

    /// @notice Mint tokens. Called by DestinationBridge after a relayed burn.
    function mint(address to, uint256 amount) external onlyBridge {
        _mint(to, amount);
    }

    /// @notice Burn tokens. Called by SourceBridge when a transfer starts.
    /// @dev This intentionally does not use ERC20 allowance: SourceBridge is
    ///      the trusted bridge contract and burns the caller's own tokens in
    ///      the same transaction in which the caller requested the bridge.
    function burn(address from, uint256 amount) external onlyBridge {
        _burn(from, amount);
    }
}
