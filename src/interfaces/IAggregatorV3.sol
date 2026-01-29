// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title Chainlink Aggregator V3 Interface
/// @notice Standard interface for Chainlink price feed contracts
/// @dev This is the interface used by all Chainlink Data Feeds
interface IAggregatorV3 {
    /// @notice Returns the number of decimals in the response
    function decimals() external view returns (uint8);

    /// @notice Returns a human-readable description of the feed
    function description() external view returns (string memory);

    /// @notice Returns the version number of the aggregator
    function version() external view returns (uint256);

    /// @notice Get data from a specific round
    /// @param _roundId The round ID to retrieve
    /// @return roundId The round ID
    /// @return answer The price answer
    /// @return startedAt Timestamp when the round started
    /// @return updatedAt Timestamp when the round was updated
    /// @return answeredInRound The round ID in which the answer was computed
    function getRoundData(uint80 _roundId)
        external
        view
        returns (
            uint80 roundId,
            int256 answer,
            uint256 startedAt,
            uint256 updatedAt,
            uint80 answeredInRound
        );

    /// @notice Get latest round data
    /// @return roundId The round ID
    /// @return answer The latest price
    /// @return startedAt Timestamp when the round started
    /// @return updatedAt Timestamp when the round was updated
    /// @return answeredInRound The round ID in which the answer was computed
    function latestRoundData()
        external
        view
        returns (
            uint80 roundId,
            int256 answer,
            uint256 startedAt,
            uint256 updatedAt,
            uint80 answeredInRound
        );
}
