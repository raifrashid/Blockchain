// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Client} from "./libraries/Client.sol";
import {IRouterClient} from "./interfaces/IRouterClient.sol";

/// @title CCIPSender
/// @notice Sends ERC20 tokens to another chain through a CCIP Router,
///         paying the CCIP fee in LINK held by this contract.
/// @dev The destination `TokenReceiver` contract for each chain must be
///      configured with `setDestinationReceiver`, and the chain must be
///      allowlisted with `allowlistDestinationChain` (as in Chainlink's
///      CCIP examples). The final recipient address is encoded in the
///      message `data`; the destination receiver decodes it and forwards
///      the delivered tokens.
contract CCIPSender is Ownable {
    using SafeERC20 for IERC20;

    IRouterClient public immutable i_router;
    IERC20 public immutable i_linkToken;

    mapping(uint64 => bool) public allowlistedDestinationChains;
    mapping(uint64 => address) public destinationReceivers;

    event DestinationChainAllowlisted(uint64 indexed destinationChainSelector, bool allowed);
    event DestinationReceiverSet(uint64 indexed destinationChainSelector, address indexed receiver);
    event TokensSent(
        bytes32 indexed messageId,
        uint64 indexed destinationChainSelector,
        address indexed receiver,
        address token,
        uint256 amount,
        uint256 fee
    );

    error ZeroAddress();
    error ZeroAmount();
    error DestinationChainNotAllowlisted(uint64 destinationChainSelector);
    error DestinationReceiverNotSet(uint64 destinationChainSelector);
    error InsufficientLinkBalance(uint256 balance, uint256 fee);

    constructor(address router, address linkToken) Ownable(msg.sender) {
        if (router == address(0) || linkToken == address(0)) {
            revert ZeroAddress();
        }
        i_router = IRouterClient(router);
        i_linkToken = IERC20(linkToken);
    }

    function allowlistDestinationChain(uint64 destinationChainSelector, bool allowed) external onlyOwner {
        allowlistedDestinationChains[destinationChainSelector] = allowed;
        emit DestinationChainAllowlisted(destinationChainSelector, allowed);
    }

    function setDestinationReceiver(uint64 destinationChainSelector, address receiver) external onlyOwner {
        if (receiver == address(0)) {
            revert ZeroAddress();
        }
        destinationReceivers[destinationChainSelector] = receiver;
        emit DestinationReceiverSet(destinationChainSelector, receiver);
    }

    /// @notice Bridge `amount` of `token` to `receiver` on the destination chain.
    /// @dev Caller must approve this contract for `amount` of `token` first.
    ///      This contract must hold enough LINK to cover the CCIP fee.
    /// @return messageId The CCIP message ID, used to trace the transfer.
    function sendTokens(uint64 destinationChainSelector, address receiver, address token, uint256 amount)
        external
        returns (bytes32 messageId)
    {
        if (!allowlistedDestinationChains[destinationChainSelector]) {
            revert DestinationChainNotAllowlisted(destinationChainSelector);
        }
        address destinationReceiver = destinationReceivers[destinationChainSelector];
        if (destinationReceiver == address(0)) {
            revert DestinationReceiverNotSet(destinationChainSelector);
        }
        if (receiver == address(0) || token == address(0)) {
            revert ZeroAddress();
        }
        if (amount == 0) {
            revert ZeroAmount();
        }

        Client.EVMTokenAmount[] memory tokenAmounts = new Client.EVMTokenAmount[](1);
        tokenAmounts[0] = Client.EVMTokenAmount({token: token, amount: amount});

        Client.EVM2AnyMessage memory message = Client.EVM2AnyMessage({
            receiver: abi.encode(destinationReceiver),
            data: abi.encode(receiver),
            tokenAmounts: tokenAmounts,
            feeToken: address(i_linkToken),
            extraArgs: Client._argsToBytes(Client.EVMExtraArgsV1({gasLimit: 200_000}))
        });

        uint256 fee = i_router.getFee(destinationChainSelector, message);
        uint256 linkBalance = i_linkToken.balanceOf(address(this));
        if (linkBalance < fee) {
            revert InsufficientLinkBalance(linkBalance, fee);
        }

        IERC20(token).safeTransferFrom(msg.sender, address(this), amount);
        i_linkToken.forceApprove(address(i_router), fee);
        IERC20(token).forceApprove(address(i_router), amount);

        messageId = i_router.ccipSend(destinationChainSelector, message);

        emit TokensSent(messageId, destinationChainSelector, receiver, token, amount, fee);
    }
}
