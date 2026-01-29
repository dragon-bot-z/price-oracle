// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IAggregatorV3} from "../interfaces/IAggregatorV3.sol";

/// @title USD Vault Example
/// @notice Example vault that tracks deposits in USD value using Chainlink
/// @dev Demonstrates practical oracle integration for DeFi protocols
contract UsdVault {
    /*//////////////////////////////////////////////////////////////
                            ERRORS
    //////////////////////////////////////////////////////////////*/

    error StalePrice();
    error InvalidPrice();
    error InsufficientBalance();
    error AmountTooSmall();

    /*//////////////////////////////////////////////////////////////
                            STATE
    //////////////////////////////////////////////////////////////*/

    /// @notice ETH/USD price feed
    IAggregatorV3 public immutable priceFeed;

    /// @notice Maximum price staleness (1 hour)
    uint256 public constant MAX_STALENESS = 1 hours;

    /// @notice Minimum deposit in USD (1 cent)
    uint256 public constant MIN_USD_DEPOSIT = 1e6; // 8 decimals

    /// @notice User balances in USD value at deposit time
    mapping(address => uint256) public usdBalances;

    /// @notice User ETH balances
    mapping(address => uint256) public ethBalances;

    /// @notice Total USD value deposited
    uint256 public totalUsdDeposited;

    /*//////////////////////////////////////////////////////////////
                            EVENTS
    //////////////////////////////////////////////////////////////*/

    event Deposited(address indexed user, uint256 ethAmount, uint256 usdValue);
    event Withdrawn(address indexed user, uint256 ethAmount, uint256 usdValue);

    /*//////////////////////////////////////////////////////////////
                            CONSTRUCTOR
    //////////////////////////////////////////////////////////////*/

    /// @notice Deploy the vault with a price feed
    /// @param _priceFeed Address of ETH/USD Chainlink feed
    constructor(address _priceFeed) {
        priceFeed = IAggregatorV3(_priceFeed);
    }

    /*//////////////////////////////////////////////////////////////
                            USER ACTIONS
    //////////////////////////////////////////////////////////////*/

    /// @notice Deposit ETH into the vault
    /// @dev Records USD value at time of deposit
    function deposit() external payable {
        uint256 usdValue = ethToUsd(msg.value);
        if (usdValue < MIN_USD_DEPOSIT) revert AmountTooSmall();

        ethBalances[msg.sender] += msg.value;
        usdBalances[msg.sender] += usdValue;
        totalUsdDeposited += usdValue;

        emit Deposited(msg.sender, msg.value, usdValue);
    }

    /// @notice Withdraw all ETH
    function withdrawAll() external {
        uint256 ethAmount = ethBalances[msg.sender];
        uint256 usdValue = usdBalances[msg.sender];
        
        if (ethAmount == 0) revert InsufficientBalance();

        ethBalances[msg.sender] = 0;
        usdBalances[msg.sender] = 0;
        totalUsdDeposited -= usdValue;

        emit Withdrawn(msg.sender, ethAmount, usdValue);

        (bool success, ) = msg.sender.call{value: ethAmount}("");
        require(success, "Transfer failed");
    }

    /// @notice Withdraw a specific USD amount worth of ETH
    /// @param usdAmount Amount in USD (8 decimals) to withdraw
    function withdrawUsd(uint256 usdAmount) external {
        if (usdBalances[msg.sender] < usdAmount) revert InsufficientBalance();

        uint256 ethAmount = usdToEth(usdAmount);
        if (ethBalances[msg.sender] < ethAmount) {
            // Price went down - user gets all their ETH
            ethAmount = ethBalances[msg.sender];
        }

        ethBalances[msg.sender] -= ethAmount;
        usdBalances[msg.sender] -= usdAmount;
        totalUsdDeposited -= usdAmount;

        emit Withdrawn(msg.sender, ethAmount, usdAmount);

        (bool success, ) = msg.sender.call{value: ethAmount}("");
        require(success, "Transfer failed");
    }

    /*//////////////////////////////////////////////////////////////
                            VIEW FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /// @notice Get current ETH price in USD
    /// @return price USD price with 8 decimals
    function getEthPrice() public view returns (uint256 price) {
        (
            ,
            int256 answer,
            ,
            uint256 updatedAt,
        ) = priceFeed.latestRoundData();

        if (block.timestamp - updatedAt > MAX_STALENESS) revert StalePrice();
        if (answer <= 0) revert InvalidPrice();

        return uint256(answer);
    }

    /// @notice Convert ETH amount to USD value
    /// @param ethAmount Amount in wei
    /// @return usdValue Value in USD (8 decimals)
    function ethToUsd(uint256 ethAmount) public view returns (uint256 usdValue) {
        uint256 price = getEthPrice();
        // ethAmount is 18 decimals, price is 8 decimals
        // result should be 8 decimals
        return (ethAmount * price) / 1e18;
    }

    /// @notice Convert USD value to ETH amount
    /// @param usdAmount Amount in USD (8 decimals)
    /// @return ethAmount Amount in wei
    function usdToEth(uint256 usdAmount) public view returns (uint256 ethAmount) {
        uint256 price = getEthPrice();
        // usdAmount is 8 decimals, price is 8 decimals
        // result should be 18 decimals
        return (usdAmount * 1e18) / price;
    }

    /// @notice Get user's current USD value (may differ from deposited)
    /// @param user Address to check
    /// @return currentUsdValue Current USD value of ETH holdings
    function getCurrentUsdValue(address user) external view returns (uint256 currentUsdValue) {
        return ethToUsd(ethBalances[user]);
    }

    /// @notice Get user's profit/loss in USD
    /// @param user Address to check
    /// @return pnl Positive = profit, negative = loss (in USD, 8 decimals)
    /// @return isProfit True if in profit
    function getPnL(address user) external view returns (uint256 pnl, bool isProfit) {
        uint256 currentValue = ethToUsd(ethBalances[user]);
        uint256 depositValue = usdBalances[user];

        if (currentValue >= depositValue) {
            return (currentValue - depositValue, true);
        } else {
            return (depositValue - currentValue, false);
        }
    }
}
