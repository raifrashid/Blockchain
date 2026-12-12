// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Test} from "forge-std/Test.sol";
import {DecentralizedStableCoin} from "../../src/DecentralizedStableCoin.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

contract DecentralizedStableCoinTest is Test {
    DecentralizedStableCoin public dsc;

    address public user = makeAddr("user");

    function setUp() public {
        dsc = new DecentralizedStableCoin();
    }

    function testNameAndSymbol() public view {
        assertEq(dsc.name(), "DecentralizedStableCoin");
        assertEq(dsc.symbol(), "DSC");
        assertEq(dsc.decimals(), 18);
    }

    function testMintByOwner() public {
        bool success = dsc.mint(user, 100 ether);
        assertTrue(success);
        assertEq(dsc.balanceOf(user), 100 ether);
        assertEq(dsc.totalSupply(), 100 ether);
    }

    function testMintRevertsIfNotOwner() public {
        vm.prank(user);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, user));
        dsc.mint(user, 100 ether);
    }

    function testMintRevertsIfToZeroAddress() public {
        vm.expectRevert(DecentralizedStableCoin.DecentralizedStableCoin__NotZeroAddress.selector);
        dsc.mint(address(0), 100 ether);
    }

    function testMintRevertsIfAmountZero() public {
        vm.expectRevert(
            DecentralizedStableCoin.DecentralizedStableCoin__AmountMustBeMoreThanZero.selector
        );
        dsc.mint(user, 0);
    }

    function testBurnByOwner() public {
        dsc.mint(address(this), 100 ether);
        dsc.burn(50 ether);
        assertEq(dsc.balanceOf(address(this)), 50 ether);
    }

    function testBurnRevertsIfNotOwner() public {
        dsc.mint(user, 100 ether);
        vm.prank(user);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, user));
        dsc.burn(1 ether);
    }

    function testBurnRevertsIfAmountZero() public {
        vm.expectRevert(
            DecentralizedStableCoin.DecentralizedStableCoin__AmountMustBeMoreThanZero.selector
        );
        dsc.burn(0);
    }

    function testBurnRevertsIfAmountExceedsBalance() public {
        dsc.mint(address(this), 10 ether);
        vm.expectRevert(
            DecentralizedStableCoin.DecentralizedStableCoin__BurnAmountExceedsBalance.selector
        );
        dsc.burn(20 ether);
    }

    function testTransferOwnership() public {
        dsc.transferOwnership(user);
        assertEq(dsc.owner(), user);
    }
}
