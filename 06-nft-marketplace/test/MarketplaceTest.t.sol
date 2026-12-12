// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {FaizyToken} from "../src/FaizyToken.sol";
import {LearnERC721} from "../src/LearnERC721.sol";
import {TokenToNFT} from "../src/TokenToNFT.sol";

contract MarketplaceTest is Test {
    FaizyToken public token;
    LearnERC721 public nft;
    TokenToNFT public shop;
    address public user = makeAddr("user");

    function setUp() public {
        token = new FaizyToken();
        nft = new LearnERC721();
        shop = new TokenToNFT(address(token), address(nft));
        // buyNFT mints via LearnERC721.mint (onlyOwner), so shop must own the NFT contract
        nft.transferOwnership(address(shop));
        token.mint(user, 20 ether);
    }

    function testApproveFiveTokensPayAndReceiveNft() public {
        assertEq(shop.NFT_PRICE(), 5 ether);

        vm.startPrank(user);
        token.approve(address(shop), 5 ether);
        shop.buyNFT("ipfs://kirdar-1");
        vm.stopPrank();

        // Payment moved: user paid 5 FAIZY, shop received 5 FAIZY
        assertEq(token.balanceOf(user), 15 ether);
        assertEq(token.balanceOf(address(shop)), 5 ether);
        // Newly minted NFT (first id = 1) belongs to the buyer
        assertEq(nft.ownerOf(1), user);
        assertEq(nft.balanceOf(user), 1);
    }

    function testSecondPurchaseMintsNextTokenId() public {
        vm.startPrank(user);
        token.approve(address(shop), 10 ether);
        shop.buyNFT("ipfs://kirdar-1");
        shop.buyNFT("ipfs://kirdar-2");
        vm.stopPrank();

        assertEq(token.balanceOf(user), 10 ether);
        assertEq(token.balanceOf(address(shop)), 10 ether);
        assertEq(nft.ownerOf(1), user);
        assertEq(nft.ownerOf(2), user);
    }

    function testBuyNftWithoutApprovalReverts() public {
        vm.prank(user);
        vm.expectRevert();
        shop.buyNFT("ipfs://kirdar-1");
    }
}
