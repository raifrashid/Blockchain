// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {KirdarFactory, ProjectToken, ProjectNFT, ProjectShop} from "../src/KirdarFactory.sol";

contract FactoryTest is Test {
    KirdarFactory public factory;
    address public creator = makeAddr("creator");

    function setUp() public {
        factory = new KirdarFactory();
    }

    function _params() internal pure returns (KirdarFactory.ProjectParams memory) {
        return KirdarFactory.ProjectParams({
            tokenName: "Kirdar Token",
            tokenSymbol: "KIR",
            tokenDecimals: 18,
            tokenSupply: 1000,
            shopStock: 100,
            nftName: "Kirdar NFT",
            nftSymbol: "KNFT",
            maxNFTs: 100,
            nftPrice: 5,
            placeholder: 0
        });
    }

    function testFactoryDeploysTokenNftAndShopInOneCall() public {
        vm.prank(creator);
        (address tokenAddr, address nftAddr, address shopAddr) = factory.createProject(_params());

        assertTrue(tokenAddr != address(0));
        assertTrue(nftAddr != address(0));
        assertTrue(shopAddr != address(0));
        assertTrue(tokenAddr != nftAddr && nftAddr != shopAddr && tokenAddr != shopAddr);

        // Recorded for lookup
        assertEq(factory.getProjectCount(), 1);
        assertEq(factory.projects(0), shopAddr);

        // Wiring: shop points at the new token and NFT
        ProjectShop shop = ProjectShop(shopAddr);
        assertEq(address(shop.token()), tokenAddr);
        assertEq(address(shop.nft()), nftAddr);
        assertEq(shop.nftPrice(), 5 ether);

        // Supply split: 100 to shop stock, 900 to creator
        ProjectToken token = ProjectToken(tokenAddr);
        assertEq(token.balanceOf(shopAddr), 100 ether);
        assertEq(token.balanceOf(creator), 900 ether);

        // Ownership: token + shop to creator, NFT to shop (so shop can mint)
        assertEq(token.owner(), creator);
        assertEq(shop.owner(), creator);
        assertEq(ProjectNFT(nftAddr).owner(), shopAddr);
    }

    function testCreatedProjectShopSellsNft() public {
        vm.prank(creator);
        (address tokenAddr, address nftAddr, address shopAddr) = factory.createProject(_params());

        vm.startPrank(creator);
        ProjectToken(tokenAddr).approve(shopAddr, 5 ether);
        ProjectShop(shopAddr).buyNFT();
        vm.stopPrank();

        assertEq(ProjectToken(tokenAddr).balanceOf(creator), 895 ether);
        assertEq(ProjectNFT(nftAddr).ownerOf(0), creator); // ProjectNFT ids start at 0
    }

    function testSecondCreatorGetsSeparateProject() public {
        address other = makeAddr("other");
        vm.prank(creator);
        (,, address shop1) = factory.createProject(_params());
        vm.prank(other);
        (,, address shop2) = factory.createProject(_params());

        assertEq(factory.getProjectCount(), 2);
        assertEq(factory.projects(0), shop1);
        assertEq(factory.projects(1), shop2);
        assertTrue(shop1 != shop2);
    }
}
