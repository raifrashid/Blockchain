// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Client} from "../../src/libraries/Client.sol";
import {IRouterClient} from "../../src/interfaces/IRouterClient.sol";

interface ICCIPReceiver {
    function ccipReceive(Client.Any2EVMMessage calldata message) external;
}

/// @notice Local stand-in for the CCIP Router. It charges a fixed LINK fee,
///         pulls the bridged tokens from the sender, delivers them to the
///         destination receiver contract, and calls `ccipReceive` — all in
///         one transaction, simulating the cross-chain delivery locally.
contract MockCCIPRouter is IRouterClient {
    using SafeERC20 for IERC20;

    uint256 public fee;
    uint64 public immutable i_sourceChainSelector;
    uint256 public nonce;
    bytes32 public lastMessageId;

    error InvalidReceiver();

    constructor(uint256 fee_, uint64 sourceChainSelector) {
        fee = fee_;
        i_sourceChainSelector = sourceChainSelector;
    }

    function setFee(uint256 fee_) external {
        fee = fee_;
    }

    function getFee(uint64, Client.EVM2AnyMessage memory) external view override returns (uint256) {
        return fee;
    }

    function isChainSupported(uint64) external pure override returns (bool) {
        return true;
    }

    function ccipSend(uint64 destinationChainSelector, Client.EVM2AnyMessage memory message)
        external
        payable
        override
        returns (bytes32 messageId)
    {
        address receiverContract = abi.decode(message.receiver, (address));
        if (receiverContract == address(0)) {
            revert InvalidReceiver();
        }

        if (fee > 0 && message.feeToken != address(0)) {
            IERC20(message.feeToken).safeTransferFrom(msg.sender, address(this), fee);
        }

        for (uint256 i = 0; i < message.tokenAmounts.length; i++) {
            Client.EVMTokenAmount memory tokenAmount = message.tokenAmounts[i];
            IERC20(tokenAmount.token).safeTransferFrom(msg.sender, receiverContract, tokenAmount.amount);
        }

        nonce++;
        messageId = keccak256(
            abi.encode(block.chainid, destinationChainSelector, msg.sender, receiverContract, message.data, nonce)
        );
        lastMessageId = messageId;

        Client.Any2EVMMessage memory incoming = Client.Any2EVMMessage({
            messageId: messageId,
            sourceChainSelector: i_sourceChainSelector,
            sender: abi.encode(msg.sender),
            data: message.data,
            destTokenAmounts: message.tokenAmounts
        });

        ICCIPReceiver(receiverContract).ccipReceive(incoming);
    }
}
