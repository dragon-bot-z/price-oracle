// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test, console2} from "forge-std/Test.sol";
import {PriceConsumer} from "../src/PriceConsumer.sol";
import {MockAggregator} from "../src/mocks/MockAggregator.sol";

contract PriceConsumerTest is Test {
    PriceConsumer public consumer;
    MockAggregator public ethFeed;
    MockAggregator public btcFeed;
    MockAggregator public linkFeed;

    address owner = address(this);
    address user = address(0x1);

    // Common prices (8 decimals)
    int256 constant ETH_PRICE = 2000e8; // $2000
    int256 constant BTC_PRICE = 40000e8; // $40000
    int256 constant LINK_PRICE = 15e8; // $15

    function setUp() public {
        consumer = new PriceConsumer();

        // Create mock feeds
        ethFeed = new MockAggregator(8, "ETH / USD", ETH_PRICE);
        btcFeed = new MockAggregator(8, "BTC / USD", BTC_PRICE);
        linkFeed = new MockAggregator(8, "LINK / USD", LINK_PRICE);

        // Register feeds
        consumer.setFeed("ETH", address(ethFeed));
        consumer.setFeed("BTC", address(btcFeed));
        consumer.setFeed("LINK", address(linkFeed));
    }

    // ============ Basic Price Queries ============

    function test_GetPrice() public view {
        uint256 price = consumer.getPrice("ETH");
        assertEq(price, uint256(ETH_PRICE));
    }

    function test_GetPriceWithMetadata() public view {
        (uint256 price, uint256 updatedAt, uint8 decimals) = consumer.getPriceWithMetadata("ETH");
        
        assertEq(price, uint256(ETH_PRICE));
        assertEq(updatedAt, block.timestamp);
        assertEq(decimals, 8);
    }

    function test_GetMultiplePrices() public view {
        assertEq(consumer.getPrice("ETH"), uint256(ETH_PRICE));
        assertEq(consumer.getPrice("BTC"), uint256(BTC_PRICE));
        assertEq(consumer.getPrice("LINK"), uint256(LINK_PRICE));
    }

    // ============ Derived Prices ============

    function test_GetDerivedPrice_ETH_BTC() public view {
        // ETH/BTC = ETH_USD / BTC_USD = 2000 / 40000 = 0.05
        // With 18 decimals: 0.05 * 1e18 = 5e16
        uint256 derived = consumer.getDerivedPrice("ETH", "BTC");
        assertEq(derived, 5e16);
    }

    function test_GetDerivedPrice_BTC_ETH() public view {
        // BTC/ETH = 40000 / 2000 = 20
        // With 18 decimals: 20 * 1e18 = 20e18
        uint256 derived = consumer.getDerivedPrice("BTC", "ETH");
        assertEq(derived, 20e18);
    }

    function test_GetDerivedPrice_SameAsset() public view {
        // ETH/ETH = 1
        uint256 derived = consumer.getDerivedPrice("ETH", "ETH");
        assertEq(derived, 1e18);
    }

    // ============ USD Value Conversion ============

    function test_GetUsdValue_ETH() public view {
        // 1 ETH at $2000 = $2000
        uint256 usdValue = consumer.getUsdValue("ETH", 1 ether, 18);
        assertEq(usdValue, 2000e8);
    }

    function test_GetUsdValue_PartialETH() public view {
        // 0.5 ETH at $2000 = $1000
        uint256 usdValue = consumer.getUsdValue("ETH", 0.5 ether, 18);
        assertEq(usdValue, 1000e8);
    }

    function test_GetUsdValue_LargeAmount() public view {
        // 100 ETH at $2000 = $200,000
        uint256 usdValue = consumer.getUsdValue("ETH", 100 ether, 18);
        assertEq(usdValue, 200_000e8);
    }

    // ============ Staleness Checks ============

    function test_RevertWhen_PriceStale() public {
        // Fast forward past max age
        vm.warp(block.timestamp + 2 hours);

        vm.expectRevert(
            abi.encodeWithSelector(
                PriceConsumer.StalePrice.selector,
                address(ethFeed),
                1, // Original timestamp
                1 hours // Max age
            )
        );
        consumer.getPrice("ETH");
    }

    function test_FreshPriceAfterUpdate() public {
        // Fast forward
        vm.warp(block.timestamp + 2 hours);

        // Update the feed
        ethFeed.setAnswer(2100e8);

        // Should work now
        uint256 price = consumer.getPrice("ETH");
        assertEq(price, 2100e8);
    }

    function test_CustomMaxPriceAge() public {
        // Set to 30 minutes
        consumer.setMaxPriceAge(30 minutes);

        // Fast forward 45 minutes
        vm.warp(block.timestamp + 45 minutes);

        // Should be stale now
        vm.expectRevert();
        consumer.getPrice("ETH");
    }

    // ============ Invalid Price Checks ============

    function test_RevertWhen_PriceZero() public {
        ethFeed.setAnswer(0);

        vm.expectRevert(
            abi.encodeWithSelector(
                PriceConsumer.InvalidPrice.selector,
                address(ethFeed),
                0
            )
        );
        consumer.getPrice("ETH");
    }

    function test_RevertWhen_PriceNegative() public {
        ethFeed.setAnswer(-100);

        vm.expectRevert(
            abi.encodeWithSelector(
                PriceConsumer.InvalidPrice.selector,
                address(ethFeed),
                -100
            )
        );
        consumer.getPrice("ETH");
    }

    // ============ Feed Management ============

    function test_RevertWhen_FeedNotSet() public {
        vm.expectRevert(
            abi.encodeWithSelector(
                PriceConsumer.FeedNotSet.selector,
                "SOL"
            )
        );
        consumer.getPrice("SOL");
    }

    function test_UpdateFeed() public {
        MockAggregator newEthFeed = new MockAggregator(8, "ETH / USD v2", 2500e8);
        consumer.setFeed("ETH", address(newEthFeed));

        assertEq(consumer.getPrice("ETH"), 2500e8);
    }

    function test_RevertWhen_NonOwnerSetsFeed() public {
        vm.prank(user);
        vm.expectRevert("Not owner");
        consumer.setFeed("SOL", address(0x123));
    }

    // ============ Edge Cases ============

    function test_VerySmallPrice() public {
        // $0.00000001 (1 satoshi worth)
        ethFeed.setAnswer(1);
        assertEq(consumer.getPrice("ETH"), 1);
    }

    function test_VeryLargePrice() public {
        // $1 trillion
        ethFeed.setAnswer(1_000_000_000_000e8);
        assertEq(consumer.getPrice("ETH"), 1_000_000_000_000e8);
    }

    // ============ Fuzz Tests ============

    function testFuzz_GetPrice(int256 price) public {
        vm.assume(price > 0);
        ethFeed.setAnswer(price);
        assertEq(consumer.getPrice("ETH"), uint256(price));
    }

    function testFuzz_DerivedPrice(uint128 basePrice, uint128 quotePrice) public {
        vm.assume(basePrice > 0 && quotePrice > 0);
        
        ethFeed.setAnswer(int256(uint256(basePrice)));
        btcFeed.setAnswer(int256(uint256(quotePrice)));

        uint256 derived = consumer.getDerivedPrice("ETH", "BTC");
        
        // Verify the math: derived = base * 1e18 / quote
        uint256 expected = (uint256(basePrice) * 1e18) / uint256(quotePrice);
        assertEq(derived, expected);
    }
}
