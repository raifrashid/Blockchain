// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {VRFV2PlusClient} from "@chainlink/contracts/src/v0.8/vrf/dev/libraries/VRFV2PlusClient.sol";
import {VRFConsumerBaseV2Plus} from "@chainlink/contracts/src/v0.8/vrf/dev/VRFConsumerBaseV2Plus.sol";

/// @notice Local stand-in for Chainlink's VRFCoordinatorV2_5Mock.
/// @dev Chainlink's own mock imports SubscriptionAPI (pragma =0.8.19), which
///      cannot compile alongside solc 0.8.20. This minimal mock implements
///      the same calls the raffle and tests use: subscriptions, consumers,
///      requestRandomWords and fulfillment.
contract MockVRFCoordinator {
    uint256 private s_nextSubscriptionId = 1;
    uint256 private s_nextRequestId = 1;

    mapping(uint256 => uint256) public subscriptionBalances;
    mapping(uint256 => address[]) public subscriptionConsumers;

    event SubscriptionCreated(uint256 indexed subId);
    event SubscriptionFunded(uint256 indexed subId, uint256 amount);
    event ConsumerAdded(uint256 indexed subId, address consumer);
    event RandomWordsRequested(uint256 indexed requestId, uint256 indexed subId, address sender);
    event RandomWordsFulfilled(uint256 indexed requestId, address consumer);

    function createSubscription() external returns (uint256 subId) {
        subId = s_nextSubscriptionId++;
        emit SubscriptionCreated(subId);
    }

    function fundSubscription(uint256 subId, uint256 amount) external {
        subscriptionBalances[subId] += amount;
        emit SubscriptionFunded(subId, amount);
    }

    function addConsumer(uint256 subId, address consumer) external {
        subscriptionConsumers[subId].push(consumer);
        emit ConsumerAdded(subId, consumer);
    }

    function requestRandomWords(VRFV2PlusClient.RandomWordsRequest calldata request)
        external
        returns (uint256 requestId)
    {
        requestId = s_nextRequestId++;
        emit RandomWordsRequested(requestId, request.subId, msg.sender);
    }

    function fulfillRandomWords(uint256 requestId, address consumer) external {
        uint256[] memory words = new uint256[](1);
        words[0] = uint256(keccak256(abi.encode(requestId, block.timestamp)));
        _fulfill(requestId, consumer, words);
    }

    function fulfillRandomWordsWithOverride(uint256 requestId, address consumer, uint256[] memory words) external {
        _fulfill(requestId, consumer, words);
    }

    function _fulfill(uint256 requestId, address consumer, uint256[] memory words) internal {
        VRFConsumerBaseV2Plus(consumer).rawFulfillRandomWords(requestId, words);
        emit RandomWordsFulfilled(requestId, consumer);
    }
}
