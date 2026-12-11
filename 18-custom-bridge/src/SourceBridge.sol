// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {BridgeToken} from "./BridgeToken.sol";

/// @title SourceBridge
/// @notice Starts a cross-chain transfer by burning tokens on the source chain.
/// @dev An authorized backend listens for TokensBurned and relays the transfer
///      to DestinationBridge on the destination chain. Transfer IDs are unique
///      and monotonically increasing so the destination can prevent replays.
contract SourceBridge is Ownable {
    BridgeToken public immutable token;

    uint256 public nextTransferId = 1;

    mapping(uint256 transferId => bool sent) public sentTransfers;
    mapping(uint64 chainId => bool allowed) public allowedDestinationChains;

    event TokensBurned(
        uint256 indexed transferId,
        address indexed sender,
        address indexed recipient,
        uint256 amount,
        uint64 destinationChainId
    );
    event DestinationChainAllowlistUpdated(uint64 indexed chainId, bool allowed);

    error SourceBridge__ZeroAmount();
    error SourceBridge__ZeroAddress();
    error SourceBridge__DestinationChainNotAllowed(uint64 destinationChainId);

    constructor(address token_) Ownable(msg.sender) {
        if (token_ == address(0)) revert SourceBridge__ZeroAddress();
        token = BridgeToken(token_);
    }

    /// @notice Allow or disallow bridging to a destination chain.
    function setDestinationChainAllowed(uint64 destinationChainId, bool allowed) external onlyOwner {
        allowedDestinationChains[destinationChainId] = allowed;
        emit DestinationChainAllowlistUpdated(destinationChainId, allowed);
    }

    /// @notice Burn `amount` tokens and create a transfer for the relayer.
    /// @param amount Amount of source-chain tokens to burn.
    /// @param destinationChainId Chain where matching tokens should be minted.
    /// @param recipient Address that should receive tokens on destination chain.
    /// @return transferId Unique ID assigned to this transfer.
    function bridgeTokens(uint256 amount, uint64 destinationChainId, address recipient)
        external
        returns (uint256 transferId)
    {
        if (amount == 0) revert SourceBridge__ZeroAmount();
        if (recipient == address(0)) revert SourceBridge__ZeroAddress();
        if (!allowedDestinationChains[destinationChainId]) {
            revert SourceBridge__DestinationChainNotAllowed(destinationChainId);
        }

        transferId = nextTransferId++;
        sentTransfers[transferId] = true;

        token.burn(msg.sender, amount);

        emit TokensBurned(transferId, msg.sender, recipient, amount, destinationChainId);
    }
}
