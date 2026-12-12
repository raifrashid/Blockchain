// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Client} from "./libraries/Client.sol";
import {IRouterClient} from "./interfaces/IRouterClient.sol";

/// @notice Base CCIP receiver: only the CCIP Router may deliver messages.
abstract contract CCIPReceiver {
    IRouterClient public immutable i_router;

    error ZeroAddress();
    error OnlyRouter(address caller);

    constructor(address router) {
        if (router == address(0)) {
            revert ZeroAddress();
        }
        i_router = IRouterClient(router);
    }

    modifier onlyRouter() {
        if (msg.sender != address(i_router)) {
            revert OnlyRouter(msg.sender);
        }
        _;
    }

    function ccipReceive(Client.Any2EVMMessage calldata message) external onlyRouter {
        _ccipReceive(message);
    }

    function _ccipReceive(Client.Any2EVMMessage calldata message) internal virtual;
}

/// @title TokenReceiver
/// @notice Receives bridged tokens from the CCIP Router and forwards them
///         to the final recipient encoded in the message data.
/// @dev In real CCIP the Router delivers the tokens to this contract
///      before calling `ccipReceive`; the local mock router does the same.
contract TokenReceiver is CCIPReceiver {
    using SafeERC20 for IERC20;

    bytes32 public lastMessageId;
    uint64 public lastSourceChainSelector;
    address public lastSender;
    address public lastRecipient;

    event TokensReceived(
        bytes32 indexed messageId,
        uint64 indexed sourceChainSelector,
        address indexed recipient,
        address sender,
        address token,
        uint256 amount
    );

    error InvalidRecipient();

    constructor(address router) CCIPReceiver(router) {}

    function _ccipReceive(Client.Any2EVMMessage calldata message) internal override {
        address recipient = abi.decode(message.data, (address));
        if (recipient == address(0)) {
            revert InvalidRecipient();
        }
        address sender = abi.decode(message.sender, (address));

        lastMessageId = message.messageId;
        lastSourceChainSelector = message.sourceChainSelector;
        lastSender = sender;
        lastRecipient = recipient;

        for (uint256 i = 0; i < message.destTokenAmounts.length; i++) {
            Client.EVMTokenAmount memory tokenAmount = message.destTokenAmounts[i];
            IERC20(tokenAmount.token).safeTransfer(recipient, tokenAmount.amount);
            emit TokensReceived(
                message.messageId,
                message.sourceChainSelector,
                recipient,
                sender,
                tokenAmount.token,
                tokenAmount.amount
            );
        }
    }
}
