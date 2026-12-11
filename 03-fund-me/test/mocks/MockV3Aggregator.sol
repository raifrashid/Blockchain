// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @notice Minimal Chainlink AggregatorV3 mock for local tests.
/// @dev The initial answer is also stored as an immutable so the mock still
///      reports it when its bytecode is etched onto another address with
///      vm.etch (etch copies code, not storage). FundMe hardcodes the
///      Sepolia ETH/USD feed address, so the test etches this mock there.
contract MockV3Aggregator {
    uint8 public immutable decimals;
    int256 private immutable i_initialAnswer;

    int256 private s_answer;
    uint256 private s_updatedAt;
    uint80 private s_roundId;

    constructor(uint8 _decimals, int256 _initialAnswer) {
        decimals = _decimals;
        i_initialAnswer = _initialAnswer;
        s_answer = _initialAnswer;
        s_updatedAt = block.timestamp;
        s_roundId = 1;
    }

    function updateAnswer(int256 _answer) public {
        s_answer = _answer;
        s_updatedAt = block.timestamp;
        s_roundId++;
    }

    function latestRoundData()
        public
        view
        returns (uint80 roundId, int256 answer, uint256 startedAt, uint256 updatedAt, uint80 answeredInRound)
    {
        answer = s_answer == 0 ? i_initialAnswer : s_answer;
        updatedAt = s_updatedAt == 0 ? block.timestamp : s_updatedAt;
        roundId = s_roundId == 0 ? 1 : s_roundId;
        return (roundId, answer, updatedAt, updatedAt, roundId);
    }

    function getRoundData(uint80)
        public
        view
        returns (uint80 roundId, int256 answer, uint256 startedAt, uint256 updatedAt, uint80 answeredInRound)
    {
        return latestRoundData();
    }

    function description() public pure returns (string memory) {
        return "MockV3Aggregator";
    }

    function version() public pure returns (uint256) {
        return 1;
    }
}
