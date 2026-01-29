// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IAggregatorV3} from "./interfaces/IAggregatorV3.sol";

/// @title Price Consumer
/// @notice Safely consume Chainlink price feeds with staleness checks
/// @dev Production-ready pattern for oracle integration
/// @custom:security-considerations
///   - Always check for stale prices
///   - Handle negative answers (shouldn't happen, but defensive)
///   - Normalize decimals when comparing different feeds
///   - Consider circuit breakers for extreme price movements
contract PriceConsumer {
    /*//////////////////////////////////////////////////////////////
                            ERRORS
    //////////////////////////////////////////////////////////////*/

    error StalePrice(address feed, uint256 updatedAt, uint256 maxAge);
    error InvalidPrice(address feed, int256 price);
    error FeedNotSet(string symbol);

    /*//////////////////////////////////////////////////////////////
                            STATE
    //////////////////////////////////////////////////////////////*/

    /// @notice Mapping of asset symbol to price feed
    mapping(string => address) public priceFeeds;

    /// @notice Maximum acceptable age for price data (default 1 hour)
    uint256 public maxPriceAge = 1 hours;

    /// @notice Contract owner
    address public owner;

    /*//////////////////////////////////////////////////////////////
                            EVENTS
    //////////////////////////////////////////////////////////////*/

    event FeedUpdated(string indexed symbol, address indexed feed);
    event MaxPriceAgeUpdated(uint256 newMaxAge);

    /*//////////////////////////////////////////////////////////////
                            CONSTRUCTOR
    //////////////////////////////////////////////////////////////*/

    constructor() {
        owner = msg.sender;
    }

    /*//////////////////////////////////////////////////////////////
                            ADMIN
    //////////////////////////////////////////////////////////////*/

    modifier onlyOwner() {
        require(msg.sender == owner, "Not owner");
        _;
    }

    /// @notice Set a price feed for an asset
    /// @param symbol Asset symbol (e.g., "ETH", "BTC")
    /// @param feed Chainlink aggregator address
    function setFeed(string calldata symbol, address feed) external onlyOwner {
        priceFeeds[symbol] = feed;
        emit FeedUpdated(symbol, feed);
    }

    /// @notice Update the maximum acceptable price age
    /// @param newMaxAge New max age in seconds
    function setMaxPriceAge(uint256 newMaxAge) external onlyOwner {
        maxPriceAge = newMaxAge;
        emit MaxPriceAgeUpdated(newMaxAge);
    }

    /*//////////////////////////////////////////////////////////////
                            PRICE QUERIES
    //////////////////////////////////////////////////////////////*/

    /// @notice Get the latest price for an asset (USD, 8 decimals)
    /// @param symbol Asset symbol (e.g., "ETH")
    /// @return price The price in USD with 8 decimals
    function getPrice(string calldata symbol) external view returns (uint256 price) {
        address feed = priceFeeds[symbol];
        if (feed == address(0)) revert FeedNotSet(symbol);

        return _getValidPrice(feed);
    }

    /// @notice Get price with full round data
    /// @param symbol Asset symbol
    /// @return price The price in USD
    /// @return updatedAt When the price was last updated
    /// @return decimals Number of decimals in the price
    function getPriceWithMetadata(string calldata symbol)
        external
        view
        returns (uint256 price, uint256 updatedAt, uint8 decimals)
    {
        address feed = priceFeeds[symbol];
        if (feed == address(0)) revert FeedNotSet(symbol);

        IAggregatorV3 aggregator = IAggregatorV3(feed);
        
        (
            ,
            int256 answer,
            ,
            uint256 timestamp,
        ) = aggregator.latestRoundData();

        _validatePrice(feed, answer, timestamp);

        return (uint256(answer), timestamp, aggregator.decimals());
    }

    /// @notice Get derived price (e.g., ETH/BTC from ETH/USD and BTC/USD)
    /// @param baseSymbol Base asset symbol (numerator)
    /// @param quoteSymbol Quote asset symbol (denominator)
    /// @return price The derived price with 18 decimals
    /// @dev Result = (basePrice / quotePrice) * 1e18
    function getDerivedPrice(string calldata baseSymbol, string calldata quoteSymbol)
        external
        view
        returns (uint256 price)
    {
        address baseFeed = priceFeeds[baseSymbol];
        address quoteFeed = priceFeeds[quoteSymbol];
        
        if (baseFeed == address(0)) revert FeedNotSet(baseSymbol);
        if (quoteFeed == address(0)) revert FeedNotSet(quoteSymbol);

        uint256 basePrice = _getValidPrice(baseFeed);
        uint256 quotePrice = _getValidPrice(quoteFeed);

        uint8 baseDecimals = IAggregatorV3(baseFeed).decimals();
        uint8 quoteDecimals = IAggregatorV3(quoteFeed).decimals();

        // Normalize to 18 decimals
        // price = (basePrice * 10^18 * 10^quoteDecimals) / (quotePrice * 10^baseDecimals)
        return (basePrice * 1e18 * (10 ** quoteDecimals)) / (quotePrice * (10 ** baseDecimals));
    }

    /// @notice Convert an amount of an asset to USD
    /// @param symbol Asset symbol
    /// @param amount Amount in asset's native decimals
    /// @param assetDecimals Decimals of the asset token
    /// @return usdValue Value in USD with 8 decimals
    function getUsdValue(
        string calldata symbol,
        uint256 amount,
        uint8 assetDecimals
    ) external view returns (uint256 usdValue) {
        address feed = priceFeeds[symbol];
        if (feed == address(0)) revert FeedNotSet(symbol);

        uint256 price = _getValidPrice(feed);

        // usdValue = amount * price / 10^assetDecimals
        // Result has same decimals as price feed (usually 8)
        return (amount * price) / (10 ** assetDecimals);
    }

    /*//////////////////////////////////////////////////////////////
                            INTERNAL
    //////////////////////////////////////////////////////////////*/

    /// @dev Get a validated price from a feed
    function _getValidPrice(address feed) internal view returns (uint256) {
        (
            ,
            int256 answer,
            ,
            uint256 updatedAt,
        ) = IAggregatorV3(feed).latestRoundData();

        _validatePrice(feed, answer, updatedAt);

        return uint256(answer);
    }

    /// @dev Validate price data
    function _validatePrice(address feed, int256 answer, uint256 updatedAt) internal view {
        // Check for stale price
        if (block.timestamp - updatedAt > maxPriceAge) {
            revert StalePrice(feed, updatedAt, maxPriceAge);
        }

        // Check for invalid price (zero or negative)
        if (answer <= 0) {
            revert InvalidPrice(feed, answer);
        }
    }
}
