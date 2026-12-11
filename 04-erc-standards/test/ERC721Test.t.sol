// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {LearnERC721} from "../src/LearnERC721.sol";

contract ERC721Test is Test {
    LearnERC721 public nft;
    address public alice = makeAddr("alice");
    address public bob = makeAddr("bob");

    function setUp() public {
        nft = new LearnERC721(); // test contract is owner, can mint
    }

    function testMintTwoNftsWithDistinctIds() public {
        uint256 id1 = nft.mint(alice, "ipfs://one");
        uint256 id2 = nft.mint(bob, "ipfs://two");
        assertEq(id1, 1);
        assertEq(id2, 2);
        assertTrue(id1 != id2);
        assertEq(nft.ownerOf(id1), alice);
        assertEq(nft.ownerOf(id2), bob);
        assertEq(nft.balanceOf(alice), 1);
        assertEq(nft.balanceOf(bob), 1);
    }

    function testTransferOneNftAndCheckOwners() public {
        uint256 id1 = nft.mint(alice, "ipfs://one");
        uint256 id2 = nft.mint(alice, "ipfs://two");

        vm.prank(alice);
        nft.transferFrom(alice, bob, id1);

        assertEq(nft.ownerOf(id1), bob);
        assertEq(nft.ownerOf(id2), alice);
        assertEq(nft.balanceOf(alice), 1);
        assertEq(nft.balanceOf(bob), 1);
    }
}
