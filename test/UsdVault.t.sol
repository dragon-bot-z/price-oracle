// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test, console2} from "forge-std/Test.sol";
import {UsdVault} from "../src/examples/UsdVault.sol";
import {MockAggregator} from "../src/mocks/MockAggregator.sol";

contract UsdVaultTest is Test {
    UsdVault public vault;
    MockAggregator public priceFeed;

    address alice = address(0x1);
    address bob = address(0x2);

    int256 constant INITIAL_ETH_PRICE = 2000e8; // $2000

    function setUp() public {
        priceFeed = new MockAggregator(8, "ETH / USD", INITIAL_ETH_PRICE);
        vault = new UsdVault(address(priceFeed));

        vm.deal(alice, 100 ether);
        vm.deal(bob, 100 ether);
    }

    // ============ Deposit Tests ============

    function test_Deposit() public {
        vm.prank(alice);
        vault.deposit{value: 1 ether}();

        assertEq(vault.ethBalances(alice), 1 ether);
        assertEq(vault.usdBalances(alice), 2000e8); // $2000
        assertEq(vault.totalUsdDeposited(), 2000e8);
    }

    function test_MultipleDeposits() public {
        vm.startPrank(alice);
        vault.deposit{value: 1 ether}();
        vault.deposit{value: 0.5 ether}();
        vm.stopPrank();

        assertEq(vault.ethBalances(alice), 1.5 ether);
        assertEq(vault.usdBalances(alice), 3000e8); // $3000
    }

    function test_RevertWhen_DepositTooSmall() public {
        vm.prank(alice);
        vm.expectRevert(UsdVault.AmountTooSmall.selector);
        vault.deposit{value: 1}(); // Way too small
    }

    // ============ Withdraw Tests ============

    function test_WithdrawAll() public {
        vm.startPrank(alice);
        vault.deposit{value: 1 ether}();
        
        uint256 balanceBefore = alice.balance;
        vault.withdrawAll();
        uint256 balanceAfter = alice.balance;
        vm.stopPrank();

        assertEq(balanceAfter - balanceBefore, 1 ether);
        assertEq(vault.ethBalances(alice), 0);
        assertEq(vault.usdBalances(alice), 0);
    }

    function test_WithdrawUsd() public {
        vm.startPrank(alice);
        vault.deposit{value: 1 ether}();

        // Withdraw $1000 worth (0.5 ETH at $2000)
        uint256 balanceBefore = alice.balance;
        vault.withdrawUsd(1000e8);
        uint256 balanceAfter = alice.balance;
        vm.stopPrank();

        assertEq(balanceAfter - balanceBefore, 0.5 ether);
        assertEq(vault.ethBalances(alice), 0.5 ether);
        assertEq(vault.usdBalances(alice), 1000e8);
    }

    function test_RevertWhen_WithdrawWithNoBalance() public {
        vm.prank(alice);
        vm.expectRevert(UsdVault.InsufficientBalance.selector);
        vault.withdrawAll();
    }

    function test_RevertWhen_WithdrawTooMuchUsd() public {
        vm.startPrank(alice);
        vault.deposit{value: 1 ether}();

        vm.expectRevert(UsdVault.InsufficientBalance.selector);
        vault.withdrawUsd(3000e8); // Only deposited $2000
        vm.stopPrank();
    }

    // ============ Price Movement Tests ============

    function test_PriceIncrease_ShowsProfit() public {
        vm.prank(alice);
        vault.deposit{value: 1 ether}();

        // ETH goes to $3000
        priceFeed.setAnswer(3000e8);

        (uint256 pnl, bool isProfit) = vault.getPnL(alice);
        assertEq(pnl, 1000e8); // $1000 profit
        assertTrue(isProfit);
    }

    function test_PriceDecrease_ShowsLoss() public {
        vm.prank(alice);
        vault.deposit{value: 1 ether}();

        // ETH drops to $1500
        priceFeed.setAnswer(1500e8);

        (uint256 pnl, bool isProfit) = vault.getPnL(alice);
        assertEq(pnl, 500e8); // $500 loss
        assertFalse(isProfit);
    }

    function test_WithdrawAfterPriceIncrease() public {
        vm.startPrank(alice);
        vault.deposit{value: 1 ether}();

        // Price doubles to $4000
        priceFeed.setAnswer(4000e8);

        // Withdraw $2000 (original deposit value)
        // At $4000/ETH, that's only 0.5 ETH now
        uint256 balanceBefore = alice.balance;
        vault.withdrawUsd(2000e8);
        uint256 balanceAfter = alice.balance;
        vm.stopPrank();

        assertEq(balanceAfter - balanceBefore, 0.5 ether);
        assertEq(vault.ethBalances(alice), 0.5 ether); // Kept the gain
    }

    function test_WithdrawAfterPriceDecrease() public {
        vm.startPrank(alice);
        vault.deposit{value: 1 ether}();

        // Price halves to $1000
        priceFeed.setAnswer(1000e8);

        // Try to withdraw $2000 (original deposit)
        // At $1000/ETH, that would need 2 ETH, but only has 1
        // Should get all their ETH
        uint256 balanceBefore = alice.balance;
        vault.withdrawUsd(2000e8);
        uint256 balanceAfter = alice.balance;
        vm.stopPrank();

        assertEq(balanceAfter - balanceBefore, 1 ether); // Gets all their ETH
    }

    // ============ Conversion Tests ============

    function test_EthToUsd() public view {
        uint256 usd = vault.ethToUsd(1 ether);
        assertEq(usd, 2000e8);
    }

    function test_UsdToEth() public view {
        uint256 eth = vault.usdToEth(2000e8);
        assertEq(eth, 1 ether);
    }

    function test_GetCurrentUsdValue() public {
        vm.prank(alice);
        vault.deposit{value: 1 ether}();

        assertEq(vault.getCurrentUsdValue(alice), 2000e8);

        // Price changes
        priceFeed.setAnswer(3000e8);
        assertEq(vault.getCurrentUsdValue(alice), 3000e8);
    }

    // ============ Stale Price Tests ============

    function test_RevertWhen_PriceStale() public {
        vm.warp(block.timestamp + 2 hours);

        vm.prank(alice);
        vm.expectRevert(UsdVault.StalePrice.selector);
        vault.deposit{value: 1 ether}();
    }

    // ============ Multiple Users ============

    function test_MultipleUsers() public {
        vm.prank(alice);
        vault.deposit{value: 2 ether}();

        vm.prank(bob);
        vault.deposit{value: 3 ether}();

        assertEq(vault.ethBalances(alice), 2 ether);
        assertEq(vault.ethBalances(bob), 3 ether);
        assertEq(vault.totalUsdDeposited(), 10000e8); // $10,000
    }

    // ============ Fuzz Tests ============

    function testFuzz_DepositAndWithdraw(uint96 amount) public {
        // Min deposit: 1 cent = 1e6 (8 decimals) in USD
        // At $2000/ETH: 1e6 USD / 2000e8 = 0.000005 ETH = 5e12 wei
        vm.assume(amount >= 5e12);

        vm.startPrank(alice);
        vm.deal(alice, amount);

        vault.deposit{value: amount}();
        assertEq(vault.ethBalances(alice), amount);

        vault.withdrawAll();
        assertEq(vault.ethBalances(alice), 0);
        assertEq(alice.balance, amount);
        vm.stopPrank();
    }

    function testFuzz_UsdConversion(uint96 ethAmount, uint128 price) public {
        vm.assume(price > 0 && price < type(uint128).max / 1e18);
        vm.assume(ethAmount > 0 && ethAmount < type(uint96).max);

        priceFeed.setAnswer(int256(uint256(price)));

        uint256 usd = vault.ethToUsd(ethAmount);
        uint256 expectedUsd = (uint256(ethAmount) * price) / 1e18;
        assertEq(usd, expectedUsd);
    }
}
