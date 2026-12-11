// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {BridgeToken} from "./BridgeToken.sol";

/// @title DestinationBridge
/// @notice Completes a cross-chain transfer by minting tokens on the
///         destination chain after an authorized backend relays a source burn.
/// @dev Every transfer ID can be processed only once. The ID is marked as
///      processed before minting, providing replay protection.
contract DestinationBridge is Ownable {
    BridgeToken public immutable token;
    address public relayer;

    mapping(uint256 transferId => bool processed) public processedTransfers;

    event TokensMinted(uint256 indexed transferId, address indexed recipient, uint256 amount);
    event RelayerUpdated(address indexed oldRelayer, address indexed newRelayer);

    error DestinationBridge__AlreadyProcessed(uint256 transferId);
    error DestinationBridge__NotRelayer();
    error DestinationBridge__ZeroAmount();
    error DestinationBridge__ZeroAddress();

    modifier onlyRelayer() {
        if (msg.sender != relayer) revert DestinationBridge__NotRelayer();
        _;
    }

    constructor(address token_, address relayer_) Ownable(msg.sender) {
        if (token_ == address(0) || relayer_ == address(0)) {
            revert DestinationBridge__ZeroAddress();
        }
        token = BridgeToken(token_);
        relayer = relayer_;
    }

    /// @notice Replace the authorized backend relayer.
    function setRelayer(address newRelayer) external onlyOwner {
        if (newRelayer == address(0)) revert DestinationBridge__ZeroAddress();
        address oldRelayer = relayer;
        relayer = newRelayer;
        emit RelayerUpdated(oldRelayer, newRelayer);
    }

    /// @notice Mint destination tokens for one confirmed source-chain burn.
    /// @param transferId Unique ID emitted by SourceBridge.
    /// @param recipient Address receiving the minted tokens.
    /// @param amount Amount burned on the source chain.
    function mintFromBridge(uint256 transferId, address recipient, uint256 amount) external onlyRelayer {
        if (amount == 0) revert DestinationBridge__ZeroAmount();
        if (recipient == address(0)) revert DestinationBridge__ZeroAddress();
        if (processedTransfers[transferId]) {
            revert DestinationBridge__AlreadyProcessed(transferId);
        }

        // Mark first so the same transfer can never be minted twice.
        processedTransfers[transferId] = true;

        token.mint(recipient, amount);

        emit TokensMinted(transferId, recipient, amount);
    }
}
