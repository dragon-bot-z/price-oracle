# Price Oracle

Chainlink Price Feed integration patterns for DeFi applications. Get real-world asset prices on-chain with proper staleness checks and security practices.

## Overview

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                         CHAINLINK PRICE FEEDS                               │
│                                                                             │
│   Off-chain data sources           On-chain aggregator                      │
│   ┌─────────────────────┐         ┌─────────────────────────────┐          │
│   │  Exchange APIs      │────┐    │  AggregatorV3               │          │
│   │  - Binance          │    │    │                             │          │
│   │  - Coinbase         │    │    │  • Decentralized oracle     │          │
│   │  - Kraken           │────┼───▶│  • Multiple node operators  │          │
│   │  - etc.             │    │    │  • Aggregated median price  │          │
│   └─────────────────────┘    │    │  • On-chain verification    │          │
│                              │    └─────────────────────────────┘          │
│   ┌─────────────────────┐    │                │                            │
│   │  Chainlink Nodes    │────┘                ▼                            │
│   │  (31 operators)     │         ┌─────────────────────────────┐          │
│   └─────────────────────┘         │  Your DeFi Protocol         │          │
│                                   │                             │          │
│                                   │  latestRoundData()          │          │
│                                   │  → price: $2,000.00         │          │
│                                   │  → updatedAt: 1706000000    │          │
│                                   │  → decimals: 8              │          │
│                                   └─────────────────────────────┘          │
│                                                                             │
└─────────────────────────────────────────────────────────────────────────────┘
```

## Why Chainlink?

| Feature | Benefit |
|---------|---------|
| **Decentralized** | 31+ independent node operators, no single point of failure |
| **Battle-tested** | Secures $75B+ in DeFi TVL |
| **Wide coverage** | 1000+ price feeds across all major chains |
| **Reliable** | 99.9%+ uptime, sub-second updates during volatility |
| **Standardized** | Same interface across all chains and feeds |

## Contracts

### PriceConsumer.sol

Multi-feed price consumer with security best practices:

```solidity
// Get a single price
uint256 ethPrice = consumer.getPrice("ETH"); // Returns 8 decimals

// Get derived price (ETH priced in BTC)
uint256 ethBtcPrice = consumer.getDerivedPrice("ETH", "BTC"); // 18 decimals

// Convert amount to USD value
uint256 usdValue = consumer.getUsdValue("ETH", 1 ether, 18); // 8 decimals
```

**Security features:**
- ✅ Staleness checks (reverts if price too old)
- ✅ Invalid price checks (zero/negative)
- ✅ Configurable max age
- ✅ Multi-feed management

### MockAggregator.sol

Test-only mock for unit testing without mainnet forks:

```solidity
MockAggregator feed = new MockAggregator(8, "ETH / USD", 2000e8);
feed.setAnswer(2500e8); // Update price
feed.setAnswerWithTimestamp(2500e8, timestamp); // With custom time
```

### UsdVault.sol (Example)

Real-world example: ETH vault that tracks deposits in USD value.

```solidity
vault.deposit{value: 1 ether}();  // Records $2000 at current price
vault.getCurrentUsdValue(user);    // Returns current value (may differ)
vault.getPnL(user);                // Returns profit/loss in USD
```

## Common Price Feed Addresses (Mainnet)

| Feed | Address | Decimals |
|------|---------|----------|
| ETH/USD | `0x5f4eC3Df9cbd43714FE2740f5E3616155c5b8419` | 8 |
| BTC/USD | `0xF4030086522a5bEEa4988F8cA5B36dbC97BeE88c` | 8 |
| LINK/USD | `0x2c1d072e956AFFC0D435Cb7AC38EF18d24d9127c` | 8 |
| USDC/USD | `0x8fFfFfd4AfB6115b954Bd326cbe7B4BA576818f6` | 8 |

[Full list →](https://docs.chain.link/data-feeds/price-feeds/addresses)

## Security Checklist

When integrating price feeds:

- [ ] **Check staleness** - Prices can become stale during network congestion
- [ ] **Validate positive** - Negative prices indicate feed issues  
- [ ] **Handle decimals** - Different feeds may have different decimals
- [ ] **Use try/catch** - Aggregator calls can revert
- [ ] **Multiple sources** - Consider fallback oracles for critical apps
- [ ] **Circuit breakers** - Pause on extreme price movements

## Build & Test

```bash
forge build
forge test -v

# With gas report
forge test --gas-report
```

## Test Results

```
39 tests passing
├── PriceConsumer: 21 tests (basic queries, derived prices, staleness, validation)
└── UsdVault: 18 tests (deposit/withdraw, price movements, conversions)

Includes 4 fuzz tests for edge case coverage.
```

## Gas Usage

| Function | Gas |
|----------|-----|
| `getPrice()` | ~25k |
| `getDerivedPrice()` | ~45k |
| `getUsdValue()` | ~27k |
| `UsdVault.deposit()` | ~105k |
| `UsdVault.withdrawAll()` | ~91k |

## Mainnet Fork Testing

For integration tests against real feeds:

```bash
forge test --fork-url $ETH_RPC_URL
```

## Learn More

- [Chainlink Docs](https://docs.chain.link/data-feeds)
- [Price Feed Addresses](https://docs.chain.link/data-feeds/price-feeds/addresses)
- [Security Best Practices](https://docs.chain.link/data-feeds/selecting-data-feeds)

## License

MIT
