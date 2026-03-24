<div align="center">

![Solidity](https://img.shields.io/badge/Solidity-^0.8.28-363636?style=for-the-badge&logo=solidity&logoColor=white)
![Foundry](https://img.shields.io/badge/Foundry-Forge-DEA584?style=for-the-badge&logo=ethereum&logoColor=white)
![OpenZeppelin](https://img.shields.io/badge/OpenZeppelin-v5.6.1-4E5EE4?style=for-the-badge&logo=openzeppelin&logoColor=white)
![License](https://img.shields.io/badge/License-MIT-green?style=for-the-badge)

# NFT Marketplace

A decentralized marketplace for listing, buying, and cancelling ERC-721 NFT listings, built with Solidity and Foundry.

</div>

## Features

- **ERC-721 agnostic**: Works with any ERC-721 compliant NFT contract
- **Ownership and approval verification**: Validates NFT ownership and marketplace approval before listing
- **Checks-Effects-Interactions**: Strict CEI pattern across all functions to prevent reentrancy
- **Reentrancy protection**: Uses OpenZeppelin's `ReentrancyGuardTransient` (EIP-1153 transient storage) for gas-efficient protection on purchases
- **Safe ETH transfers**: Uses `Address.sendValue` instead of raw `.call{value:}` for better error propagation
- **Excess refund**: Automatically refunds overpayment to the buyer
- **Custom errors**: Gas-efficient error handling with descriptive parameters for debugging

## Contract Interface

| Function | Access | Description |
|---|---|---|
| `listNft(address nftAddress_, uint256 tokenId_, uint256 price_)` | NFT Owner | Lists an NFT for sale at the specified price in wei |
| `buyNft(address nftAddress_, uint256 tokenId_)` | Anyone (payable) | Purchases a listed NFT, sends ETH to seller, refunds excess |
| `cancelList(address nftAddress_, uint256 tokenId_)` | Listing Seller | Cancels an active listing |
| `listingsMap(address, uint256)` | View | Returns listing details (tokenId, price, seller, nftAddress) |

## Project Structure

```
src/
  NFTMarketplace.sol       # Core marketplace contract
test/
  NFTMarketplace.t.sol     # Unit + fuzz tests (17 tests)
lib/
  forge-std/               # Foundry standard library
  openzeppelin-contracts/  # OpenZeppelin v5.6.1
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

# Run tests with gas report
forge test --gas-report

# Format code
forge fmt
```

## Testing

The test suite includes **15 deterministic tests** and **2 fuzz tests**:

- `listNft`: happy path, zero price, duplicate listing, unauthorized owner, missing approval, fuzz prices
- `buyNft`: happy path, excess refund, unlisted NFT, insufficient payment, seller ETH rejection, buyer refund rejection, fuzz payment amounts
- `cancelList`: happy path, unlisted NFT, unauthorized cancellation, relist after cancel

```shell
# Run with verbose traces
forge test -vvv

# Run only fuzz tests
forge test --match-test testFuzz
```
