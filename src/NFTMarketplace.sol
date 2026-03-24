// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {ReentrancyGuardTransient} from "@openzeppelin/contracts/utils/ReentrancyGuardTransient.sol";
import {IERC721} from "@openzeppelin/contracts/token/ERC721/IERC721.sol";
import {Address} from "@openzeppelin/contracts/utils/Address.sol";

contract NFTMarketplace is Ownable, ReentrancyGuardTransient {
    struct Listing {
        uint256 tokenId;
        uint256 price;
        address seller;
        address nftAddress;
    }

    mapping(address => mapping(uint256 => Listing)) public listingsMap;

    event NFTListed(address indexed seller, address indexed nftAddress, uint256 indexed tokenId, uint256 price);
    event NFTListingCancelled(address indexed seller, address indexed nftAddress, uint256 indexed tokenId);
    event NFTPurchased(address indexed buyer, address indexed nftAddress, uint256 indexed tokenId, uint256 price);

    error NFTMarketplace__PriceMustBeGreaterThanZero();
    error NFTMarketplace__AlreadyListed(address nftAddress, uint256 tokenId);
    error NFTMarketplace__NotNftOwner(address caller, address nftOwner);
    error NFTMarketplace__MarketplaceNotApproved(address nftAddress, uint256 tokenId);
    error NFTMarketplace__NotListed(address nftAddress, uint256 tokenId);
    error NFTMarketplace__InsufficientPayment(uint256 sent, uint256 required);
    error NFTMarketplace__NotSeller(address caller, address seller);

    constructor() Ownable(msg.sender) {}

    /// @notice Lists an NFT for sale on the marketplace
    /// @dev Caller must own the NFT and have approved this contract to transfer it
    /// @param nftAddress_ The address of the NFT contract
    /// @param tokenId_ The token ID to list
    /// @param price_ The sale price in wei (must be > 0)
    function listNft(address nftAddress_, uint256 tokenId_, uint256 price_) external {
        // Checks
        if (price_ <= 0) revert NFTMarketplace__PriceMustBeGreaterThanZero();
        if (listingsMap[nftAddress_][tokenId_].price != 0) {
            revert NFTMarketplace__AlreadyListed(nftAddress_, tokenId_);
        }

        IERC721 nftContract_ = IERC721(nftAddress_);
        address nftOwner_ = nftContract_.ownerOf(tokenId_);
        if (nftOwner_ != msg.sender) revert NFTMarketplace__NotNftOwner(msg.sender, nftOwner_);

        bool isApproved_ = nftContract_.getApproved(tokenId_) == address(this)
            || nftContract_.isApprovedForAll(msg.sender, address(this));
        if (!isApproved_) revert NFTMarketplace__MarketplaceNotApproved(nftAddress_, tokenId_);

        // Effects
        listingsMap[nftAddress_][tokenId_] =
            Listing({tokenId: tokenId_, price: price_, seller: msg.sender, nftAddress: nftAddress_});

        emit NFTListed(msg.sender, nftAddress_, tokenId_, price_);
    }

    /// @notice Purchases a listed NFT
    /// @dev Sends the listing price to the seller and refunds any excess ETH to the buyer
    /// @param nftAddress_ The address of the NFT contract
    /// @param tokenId_ The token ID to purchase
    function buyNft(address nftAddress_, uint256 tokenId_) external payable nonReentrant {
        Listing memory listedItem_ = listingsMap[nftAddress_][tokenId_];

        // Checks
        if (listedItem_.price == 0) revert NFTMarketplace__NotListed(nftAddress_, tokenId_);
        if (msg.value < listedItem_.price) {
            revert NFTMarketplace__InsufficientPayment(msg.value, listedItem_.price);
        }

        // Effects
        delete listingsMap[nftAddress_][tokenId_];
        emit NFTPurchased(msg.sender, nftAddress_, tokenId_, listedItem_.price);

        // Interactions
        IERC721(nftAddress_).safeTransferFrom(listedItem_.seller, msg.sender, tokenId_);
        Address.sendValue(payable(listedItem_.seller), listedItem_.price);

        uint256 excess_ = msg.value - listedItem_.price;
        if (excess_ > 0) {
            Address.sendValue(payable(msg.sender), excess_);
        }
    }

    /// @notice Cancels an existing NFT listing
    /// @dev Only the original seller can cancel their listing
    /// @param nftAddress_ The address of the NFT contract
    /// @param tokenId_ The token ID to delist
    function cancelList(address nftAddress_, uint256 tokenId_) external {
        Listing memory listedItem_ = listingsMap[nftAddress_][tokenId_];

        // Checks
        if (listedItem_.price == 0) revert NFTMarketplace__NotListed(nftAddress_, tokenId_);
        if (listedItem_.seller != msg.sender) revert NFTMarketplace__NotSeller(msg.sender, listedItem_.seller);

        // Effects
        delete listingsMap[nftAddress_][tokenId_];

        emit NFTListingCancelled(msg.sender, nftAddress_, tokenId_);
    }
}
