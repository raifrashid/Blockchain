// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;
import {Test} from "forge-std/Test.sol";
import {EIP712Verify} from "../src/EIP712Verify.sol";
contract EIP712VerifyTest is Test {
    EIP712Verify verifier;
    uint256 fromPk = 0xA11CE;
    address from; address to;
    string content = "Hello Faizy, EIP-712!";
    function setUp() public { verifier = new EIP712Verify(); from = vm.addr(fromPk); to = vm.addr(0xB0B); }
    function _sign(address _from, address _to, string memory _content) internal view returns (uint8 v, bytes32 r, bytes32 s) {
        return vm.sign(fromPk, verifier.getMessageHash(_from, _to, _content));
    }
    function testValidSignatureVerifies() public view {
        (uint8 v, bytes32 r, bytes32 s) = _sign(from, to, content);
        assertTrue(verifier.verify(from, to, content, v, r, s));
    }
    function testRecoverSigner() public view {
        (uint8 v, bytes32 r, bytes32 s) = _sign(from, to, content);
        assertEq(verifier.recoverSigner(from, to, content, v, r, s), from);
    }
    function testTamperedContentFails() public view {
        (uint8 v, bytes32 r, bytes32 s) = _sign(from, to, content);
        assertFalse(verifier.verify(from, to, "ghalat message", v, r, s));
    }
    function testTamperedRecipientFails() public view {
        (uint8 v, bytes32 r, bytes32 s) = _sign(from, to, content);
        assertFalse(verifier.verify(from, vm.addr(0xCAFE), content, v, r, s));
    }
    function testTamperedSenderFails() public view {
        (uint8 v, bytes32 r, bytes32 s) = _sign(from, to, content);
        assertFalse(verifier.verify(vm.addr(0xCAFE), to, content, v, r, s));
    }
}
