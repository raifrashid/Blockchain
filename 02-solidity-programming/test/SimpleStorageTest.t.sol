// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {SimpleStorage} from "../src/SimpleStorage.sol";
import {LearnEnum} from "../src/LearnEnum.sol";
import {LearnTypes} from "../src/LearnTypes.sol";
import {IntegerTypes} from "../src/IntegerTypes.sol";

contract SimpleStorageTest is Test {
    SimpleStorage public simpleStorage;
    LearnEnum public learnEnum;
    LearnTypes public learnTypes;
    IntegerTypes public integerTypes;
    address public user = makeAddr("user");

    event ValueChanged(uint256 newValue);

    function setUp() public {
        simpleStorage = new SimpleStorage();
        learnEnum = new LearnEnum();
        learnTypes = new LearnTypes();
        integerTypes = new IntegerTypes();
    }

    function testInitialValueIsZero() public view {
        assertEq(simpleStorage.retrieve(), 0);
    }

    function testStoreUpdatesValue() public {
        vm.prank(user);
        simpleStorage.store(42);
        assertEq(simpleStorage.retrieve(), 42);
    }

    function testStoreEmitsEvent() public {
        vm.expectEmit(false, false, false, true, address(simpleStorage));
        emit ValueChanged(7);
        vm.prank(user);
        simpleStorage.store(7);
    }

    function testStoreOverwritesPreviousValue() public {
        simpleStorage.store(10);
        simpleStorage.store(99);
        assertEq(simpleStorage.retrieve(), 99);
    }

    function testLearnEnumSetGetCancelReset() public {
        assertEq(uint256(learnEnum.get()), uint256(LearnEnum.Status.Pending));
        learnEnum.set(LearnEnum.Status.Shipped);
        assertEq(uint256(learnEnum.get()), uint256(LearnEnum.Status.Shipped));
        learnEnum.cancel();
        assertEq(uint256(learnEnum.get()), uint256(LearnEnum.Status.Canceled));
        learnEnum.reset();
        assertEq(uint256(learnEnum.get()), uint256(LearnEnum.Status.Pending));
    }

    function testLearnTypesValues() public view {
        assertEq(learnTypes.myUint(), 42);
        assertEq(learnTypes.myInt(), -10);
        assertEq(learnTypes.myString(), "Hello Faizy");
        assertTrue(learnTypes.myBool());
        assertEq(learnTypes.myAddress(), 0x5B38Da6a701c568545dCfcB03FcB875f56beddC4);
    }

    function testIntegerTypesValues() public view {
        assertEq(integerTypes.smallUint(), 255);
        assertEq(integerTypes.mediumUint(), 65535);
        assertEq(integerTypes.bigUint(), 1000000);
        assertEq(integerTypes.smallInt(), -128);
        assertEq(integerTypes.bigInt(), -1000000);
    }
}
