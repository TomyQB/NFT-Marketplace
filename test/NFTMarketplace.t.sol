// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Test} from "forge-std/Test.sol";
import {NFTMarketplace} from "../src/NFTMarketplace.sol";
import {ERC721} from "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import {IERC721Receiver} from "@openzeppelin/contracts/token/ERC721/IERC721Receiver.sol";
import {Errors} from "@openzeppelin/contracts/utils/Errors.sol";

contract MockERC721 is ERC721 {
    constructor() ERC721("MockNFT", "MNFT") {}

    function mint(address to_, uint256 tokenId_) external {
        _mint(to_, tokenId_);
    }
}

/// @dev Rejects all ETH transfers — used to test seller payment failure
contract RejectEther {}

/// @dev Accepts NFTs but rejects ETH — used to test buyer refund failure
contract RejectEtherButAcceptNft is IERC721Receiver {
    function onERC721Received(address, address, uint256, bytes calldata) external pure returns (bytes4) {
        return IERC721Receiver.onERC721Received.selector;
    }
}

contract NFTMarketplaceTest is Test {
    NFTMarketplace marketplace;
    MockERC721 mockNft;

    address seller = vm.addr(1);
    address buyer = vm.addr(2);
    address attacker = vm.addr(3);

    uint256 constant TOKEN_ID = 1;
    uint256 constant LISTING_PRICE = 1 ether;

    event NFTListed(address indexed seller, address indexed nftAddress, uint256 indexed tokenId, uint256 price);
    event NFTListingCancelled(address indexed seller, address indexed nftAddress, uint256 indexed tokenId);
    event NFTPurchased(address indexed buyer, address indexed nftAddress, uint256 indexed tokenId, uint256 price);

    function setUp() public {
        marketplace = new NFTMarketplace();
        mockNft = new MockERC721();

        mockNft.mint(seller, TOKEN_ID);

        vm.prank(seller);
        mockNft.approve(address(marketplace), TOKEN_ID);

        vm.deal(buyer, 10 ether);
    }

    function _listNft() internal {
        vm.prank(seller);
        marketplace.listNft(address(mockNft), TOKEN_ID, LISTING_PRICE);
    }

    // ============================================================
    //                         listNft
    // ============================================================

    function test_listNft_happyPath() public {
        vm.expectEmit(true, true, true, true);
        emit NFTListed(seller, address(mockNft), TOKEN_ID, LISTING_PRICE);

        _listNft();

        (uint256 tokenId_, uint256 price_, address listedSeller_, address nftAddress_) =
            marketplace.listingsMap(address(mockNft), TOKEN_ID);
        assertEq(tokenId_, TOKEN_ID);
        assertEq(price_, LISTING_PRICE);
        assertEq(listedSeller_, seller);
        assertEq(nftAddress_, address(mockNft));
    }

    function test_listNft_revertsWhenPriceIsZero() public {
        vm.expectRevert(NFTMarketplace.NFTMarketplace__PriceMustBeGreaterThanZero.selector);
        vm.prank(seller);
        marketplace.listNft(address(mockNft), TOKEN_ID, 0);
    }

    function test_listNft_revertsWhenAlreadyListed() public {
        _listNft();

        vm.expectRevert(
            abi.encodeWithSelector(NFTMarketplace.NFTMarketplace__AlreadyListed.selector, address(mockNft), TOKEN_ID)
        );
        vm.prank(seller);
        marketplace.listNft(address(mockNft), TOKEN_ID, LISTING_PRICE);
    }

    function test_listNft_revertsWhenNotNftOwner() public {
        vm.expectRevert(abi.encodeWithSelector(NFTMarketplace.NFTMarketplace__NotNftOwner.selector, attacker, seller));
        vm.prank(attacker);
        marketplace.listNft(address(mockNft), TOKEN_ID, LISTING_PRICE);
    }

    function test_listNft_revertsWhenMarketplaceNotApproved() public {
        uint256 unapprovedTokenId_ = 2;
        mockNft.mint(seller, unapprovedTokenId_);

        vm.expectRevert(
            abi.encodeWithSelector(
                NFTMarketplace.NFTMarketplace__MarketplaceNotApproved.selector, address(mockNft), unapprovedTokenId_
            )
        );
        vm.prank(seller);
        marketplace.listNft(address(mockNft), unapprovedTokenId_, LISTING_PRICE);
    }

    function testFuzz_listNft_withVariousPrices(uint256 price_) public {
        vm.assume(price_ > 0);

        vm.prank(seller);
        marketplace.listNft(address(mockNft), TOKEN_ID, price_);

        (, uint256 storedPrice_,,) = marketplace.listingsMap(address(mockNft), TOKEN_ID);
        assertEq(storedPrice_, price_);
    }

    // ============================================================
    //                          buyNft
    // ============================================================

    function test_buyNft_happyPath() public {
        _listNft();
        uint256 sellerBalanceBefore_ = seller.balance;

        vm.expectEmit(true, true, true, true);
        emit NFTPurchased(buyer, address(mockNft), TOKEN_ID, LISTING_PRICE);

        vm.prank(buyer);
        marketplace.buyNft{value: LISTING_PRICE}(address(mockNft), TOKEN_ID);

        assertEq(mockNft.ownerOf(TOKEN_ID), buyer);
        assertEq(seller.balance, sellerBalanceBefore_ + LISTING_PRICE);

        (, uint256 price_,,) = marketplace.listingsMap(address(mockNft), TOKEN_ID);
        assertEq(price_, 0);
    }

    function test_buyNft_refundsExcessPayment() public {
        _listNft();
        uint256 overpayment_ = 2 ether;
        uint256 buyerBalanceBefore_ = buyer.balance;

        vm.prank(buyer);
        marketplace.buyNft{value: overpayment_}(address(mockNft), TOKEN_ID);

        assertEq(buyer.balance, buyerBalanceBefore_ - LISTING_PRICE);
    }

    function test_buyNft_revertsWhenNotListed() public {
        vm.expectRevert(
            abi.encodeWithSelector(NFTMarketplace.NFTMarketplace__NotListed.selector, address(mockNft), TOKEN_ID)
        );
        vm.prank(buyer);
        marketplace.buyNft{value: LISTING_PRICE}(address(mockNft), TOKEN_ID);
    }

    function test_buyNft_revertsWhenInsufficientPayment() public {
        _listNft();

        uint256 lowPayment_ = 0.5 ether;
        vm.expectRevert(
            abi.encodeWithSelector(
                NFTMarketplace.NFTMarketplace__InsufficientPayment.selector, lowPayment_, LISTING_PRICE
            )
        );
        vm.prank(buyer);
        marketplace.buyNft{value: lowPayment_}(address(mockNft), TOKEN_ID);
    }

    function test_buyNft_revertsWhenSellerCannotReceiveEth() public {
        RejectEther rejectSeller_ = new RejectEther();
        uint256 rejectTokenId_ = 99;
        mockNft.mint(address(rejectSeller_), rejectTokenId_);

        vm.startPrank(address(rejectSeller_));
        mockNft.approve(address(marketplace), rejectTokenId_);
        marketplace.listNft(address(mockNft), rejectTokenId_, LISTING_PRICE);
        vm.stopPrank();

        vm.expectRevert();
        vm.prank(buyer);
        marketplace.buyNft{value: LISTING_PRICE}(address(mockNft), rejectTokenId_);
    }

    function test_buyNft_revertsWhenBuyerCannotReceiveRefund() public {
        _listNft();
        RejectEtherButAcceptNft rejectBuyer_ = new RejectEtherButAcceptNft();
        vm.deal(address(rejectBuyer_), 2 ether);

        vm.expectRevert(Errors.FailedCall.selector);
        vm.prank(address(rejectBuyer_));
        marketplace.buyNft{value: 2 ether}(address(mockNft), TOKEN_ID);
    }

    function testFuzz_buyNft_withVariousPaymentAmounts(uint256 payment_) public {
        payment_ = bound(payment_, LISTING_PRICE, 100 ether);
        _listNft();

        vm.deal(buyer, payment_);
        uint256 sellerBalanceBefore_ = seller.balance;

        vm.prank(buyer);
        marketplace.buyNft{value: payment_}(address(mockNft), TOKEN_ID);

        assertEq(mockNft.ownerOf(TOKEN_ID), buyer);
        assertEq(seller.balance, sellerBalanceBefore_ + LISTING_PRICE);
        assertEq(buyer.balance, payment_ - LISTING_PRICE);
    }

    // ============================================================
    //                        cancelList
    // ============================================================

    function test_cancelList_happyPath() public {
        _listNft();

        vm.expectEmit(true, true, true, true);
        emit NFTListingCancelled(seller, address(mockNft), TOKEN_ID);

        vm.prank(seller);
        marketplace.cancelList(address(mockNft), TOKEN_ID);

        (, uint256 price_,,) = marketplace.listingsMap(address(mockNft), TOKEN_ID);
        assertEq(price_, 0);
        assertEq(mockNft.ownerOf(TOKEN_ID), seller);
    }

    function test_cancelList_revertsWhenNotListed() public {
        vm.expectRevert(
            abi.encodeWithSelector(NFTMarketplace.NFTMarketplace__NotListed.selector, address(mockNft), TOKEN_ID)
        );
        vm.prank(seller);
        marketplace.cancelList(address(mockNft), TOKEN_ID);
    }

    function test_cancelList_revertsWhenNotSeller() public {
        _listNft();

        vm.expectRevert(abi.encodeWithSelector(NFTMarketplace.NFTMarketplace__NotSeller.selector, attacker, seller));
        vm.prank(attacker);
        marketplace.cancelList(address(mockNft), TOKEN_ID);
    }

    function test_cancelList_allowsRelistingAfterCancel() public {
        _listNft();

        vm.prank(seller);
        marketplace.cancelList(address(mockNft), TOKEN_ID);

        vm.prank(seller);
        mockNft.approve(address(marketplace), TOKEN_ID);

        uint256 newPrice_ = 2 ether;
        vm.prank(seller);
        marketplace.listNft(address(mockNft), TOKEN_ID, newPrice_);

        (, uint256 price_,,) = marketplace.listingsMap(address(mockNft), TOKEN_ID);
        assertEq(price_, newPrice_);
    }
}
