# AutoPortfolio

A decentralized index fund smart contract that enables users to invest in professionally managed, diversified crypto portfolios.

## Overview

AutoPortfolio allows fund managers to create weighted asset portfolios that users can invest in through share tokens. Users get automated exposure to diversified crypto investments without managing individual assets.

## Key Features

- **Diversified Portfolios**: Managers create funds with custom asset allocations
- **Share Token System**: Proportional ownership through fungible share tokens
- **Automated Investment**: Simple STX deposits converted to portfolio shares
- **Management Fees**: Built-in fee collection for fund managers (2% annual)
- **Flexible Withdrawals**: Exit positions anytime at current share value
- **Portfolio Rebalancing**: Managers can maintain target asset weights

## Usage

### For Fund Managers
- `create-portfolio(name, assets, weights)` - Create new investment fund
- `rebalance-portfolio(portfolio-id)` - Maintain target allocations
- `collect-management-fee(portfolio-id)` - Collect earned fees

### For Investors
- `invest(portfolio-id, amount)` - Buy shares in a fund (min 1 STX)
- `withdraw(portfolio-id, share-amount)` - Sell shares back to STX
- `get-user-position(user, portfolio-id)` - Check your holdings

## Portfolio Structure

Portfolios support up to 10 different assets with custom weight allocations. Weights must sum to 100% (10,000 basis points).

**Example**: DeFi Index with 40% BTC, 30% ETH, 20% governance tokens, 10% stablecoins.

Built for investors seeking diversified crypto exposure with professional management.