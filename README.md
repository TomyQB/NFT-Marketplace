<div align="center">

![Solidity](https://img.shields.io/badge/Solidity-^0.8.28-363636?style=for-the-badge&logo=solidity&logoColor=white) ![Foundry](https://img.shields.io/badge/Foundry-Forge-DEA584?style=for-the-badge&logo=ethereum&logoColor=white) ![OpenZeppelin](https://img.shields.io/badge/OpenZeppelin-v5.6.1-4E5EE4?style=for-the-badge&logo=openzeppelin&logoColor=white) ![License](https://img.shields.io/badge/License-MIT-green?style=for-the-badge)

# NFT Marketplace

Decentralized smart contract for listing, buying, and cancelling ERC-721 token sales with non-custodial design and built-in reentrancy protection.

</div>

## Features

- **Non-custodial listings**: NFTs remain in the seller's wallet until purchased, requiring only marketplace approval
- **Automatic refunds**: Overpayments are refunded to the buyer in the same transaction
- **Gas-efficient reentrancy guard**: Uses `ReentrancyGuardTransient` (EIP-1153 transient storage) for lower gas costs on purchases
- **Safe ETH transfers**: All payments use OpenZeppelin's `Address.sendValue` instead of raw `.call{}`
- **Custom errors**: Every revert condition uses typed errors with parameters for cheaper reverts and better debugging
- **CEI pattern**: All functions strictly follow Checks-Effects-Interactions ordering
- **No admin privileges**: The contract has no owner or admin functions, operating as a fully permissionless protocol

## Overview

NFT marketplaces typically require trust in a centralized platform to custody assets and settle trades. This contract enables peer-to-peer, fixed-price NFT sales directly on-chain without intermediaries, admin privileges, or custody transfers until the moment of purchase.

The marketplace operates as a metadata registry rather than an escrow. Sellers list their NFTs by granting approval to the contract, which stores the listing details (token, price, seller). When a buyer sends ETH to purchase, the contract atomically transfers the NFT to the buyer, sends payment to the seller, and refunds any excess, all in a single transaction protected by transient-storage reentrancy guards.

## Contract Interface

| Function | Access | Description |
|---|---|---|
| `listNft(address nftAddress_, uint256 tokenId_, uint256 price_)` | External | Lists an NFT for sale. Caller must own the token and have approved the marketplace |
| `buyNft(address nftAddress_, uint256 tokenId_)` | External payable | Purchases a listed NFT. Transfers token to buyer, sends ETH to seller, refunds excess |
| `cancelList(address nftAddress_, uint256 tokenId_)` | External | Cancels an active listing. Only the original seller can cancel |

### Events

| Event | Description |
|---|---|
| `NFTListed(address seller, address nftAddress, uint256 tokenId, uint256 price)` | Emitted when an NFT is listed for sale |
| `NFTPurchased(address buyer, address nftAddress, uint256 tokenId, uint256 price)` | Emitted when a listed NFT is purchased |
| `NFTListingCancelled(address seller, address nftAddress, uint256 tokenId)` | Emitted when a listing is cancelled |

### Errors

| Error | Trigger |
|---|---|
| `NFTMarketplace__PriceMustBeGreaterThanZero()` | Listing with zero price |
| `NFTMarketplace__AlreadyListed(nftAddress, tokenId)` | Listing an already-listed token |
| `NFTMarketplace__NotNftOwner(caller, owner)` | Non-owner attempts to list |
| `NFTMarketplace__MarketplaceNotApproved(nftAddress, tokenId)` | Listing without marketplace approval |
| `NFTMarketplace__NotListed(nftAddress, tokenId)` | Buying or cancelling a non-existent listing |
| `NFTMarketplace__InsufficientPayment(sent, required)` | Payment below listing price |
| `NFTMarketplace__NotSeller(caller, seller)` | Non-seller attempts to cancel |

## Project Structure

```
src/
  NFTMarketplace.sol         # Core marketplace contract
test/
  NFTMarketplace.t.sol       # Test suite (17 tests)
script/                      # Deployment scripts (empty)
lib/
  openzeppelin-contracts/    # v5.6.1
  forge-std/                 # v1.15.0
.github/workflows/
  test.yml                   # CI: fmt, build, test
```

## Requirements

- [Foundry](https://book.getfoundry.sh/getting-started/installation)

## Usage

```shell
# Install dependencies
forge install

# Build
forge build

# Run tests
forge test

# Run tests with traces
forge test -vvv

# Check formatting
forge fmt --check

# Build with contract sizes
forge build --sizes
```

## Testing

The test suite includes **15 deterministic tests** and **2 fuzz tests** covering all contract functions:

- **Happy path**: Successful listing, purchase (with payment and NFT transfer verification), and cancellation
- **Revert cases**: Zero price, duplicate listing, non-owner listing, missing approval, insufficient payment, non-existent listing, unauthorized cancellation
- **Edge cases**: Overpayment refunds, seller ETH rejection, buyer refund failure, relisting after cancellation
- **Fuzz tests**: Variable listing prices and payment amounts with bounded ranges

```shell
# Run with gas report
forge test --gas-report

# Run specific test
forge test --match-test test_buyNft_happyPath -vvv
```
