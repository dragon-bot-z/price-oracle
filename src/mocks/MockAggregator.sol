// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IAggregatorV3} from "../interfaces/IAggregatorV3.sol";

/// @title Mock Chainlink Aggregator
/// @notice Test-only mock for Chainlink price feeds
/// @dev Use this to test oracle-dependent contracts without mainnet forks
contract MockAggregator is IAggregatorV3 {
    uint8 private immutable _decimals;
    string private _description;
    uint256 private constant VERSION = 4;

    int256 private _answer;
    uint80 private _roundId;
    uint256 private _updatedAt;

    struct Round {
        int256 answer;
        uint256 startedAt;
        uint256 updatedAt;
    }

    mapping(uint80 => Round) private rounds;

    /// @notice Deploy a mock aggregator
    /// @param decimals_ Number of decimals in price (8 for USD feeds)
    /// @param description_ Human-readable description
    /// @param initialAnswer Initial price value
    constructor(uint8 decimals_, string memory description_, int256 initialAnswer) {
        _decimals = decimals_;
        _description = description_;
        _setAnswer(initialAnswer);
    }

    /// @notice Get the number of decimals
    function decimals() external view override returns (uint8) {
        return _decimals;
    }

    /// @notice Get the description
    function description() external view override returns (string memory) {
        return _description;
    }

    /// @notice Get the version
    function version() external pure override returns (uint256) {
        return VERSION;
    }

    /// @notice Get data from a specific round
    function getRoundData(uint80 roundId_)
        external
        view
        override
        returns (
            uint80 roundId,
            int256 answer,
            uint256 startedAt,
            uint256 updatedAt,
            uint80 answeredInRound
        )
    {
        Round memory round = rounds[roundId_];
        require(round.updatedAt > 0, "Round not found");
        
        return (
            roundId_,
            round.answer,
            round.startedAt,
            round.updatedAt,
            roundId_
        );
    }

    /// @notice Get the latest round data
    function latestRoundData()
        external
        view
        override
        returns (
            uint80 roundId,
            int256 answer,
            uint256 startedAt,
            uint256 updatedAt,
            uint80 answeredInRound
        )
    {
        Round memory round = rounds[_roundId];
        return (
            _roundId,
            round.answer,
            round.startedAt,
            round.updatedAt,
            _roundId
        );
    }

    // ============ Test Helpers ============

    /// @notice Set a new price answer (test only)
    /// @param answer_ The new price
    function setAnswer(int256 answer_) external {
        _setAnswer(answer_);
    }

    /// @notice Set answer with custom timestamp (test only)
    /// @param answer_ The new price
    /// @param timestamp The update timestamp
    function setAnswerWithTimestamp(int256 answer_, uint256 timestamp) external {
        _roundId++;
        rounds[_roundId] = Round({
            answer: answer_,
            startedAt: timestamp,
            updatedAt: timestamp
        });
        _answer = answer_;
        _updatedAt = timestamp;
    }

    function _setAnswer(int256 answer_) private {
        _roundId++;
        rounds[_roundId] = Round({
            answer: answer_,
            startedAt: block.timestamp,
            updatedAt: block.timestamp
        });
        _answer = answer_;
        _updatedAt = block.timestamp;
    }
}
