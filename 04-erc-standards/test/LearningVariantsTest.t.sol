// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {LearnERC20Only} from "../src/LearnERC20Only.sol";
import {LearnERC20Ownable} from "../src/LearnERC20Ownable.sol";
import {LearnOwnableOnly} from "../src/LearnOwnableOnly.sol";
import {LearnPausableToken} from "../src/LearnPausableToken.sol";

// Learning-variant files: deploy smoke tests (main assignment tests are in the other files).
contract LearningVariantsTest is Test {
    function testLearningVariantsDeploy() public {
        assertTrue(address(new LearnERC20Only()) != address(0));
        assertTrue(address(new LearnERC20Ownable()) != address(0));
        assertTrue(address(new LearnOwnableOnly()) != address(0));
        assertTrue(address(new LearnPausableToken()) != address(0));
    }
}
