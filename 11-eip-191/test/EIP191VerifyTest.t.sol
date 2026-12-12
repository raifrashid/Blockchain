// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;
import {Test} from "forge-std/Test.sol";
import {EIP191Verify} from "../src/EIP191Verify.sol";
contract EIP191VerifyTest is Test {
    EIP191Verify verifier;
    uint256 signerPk = 0xA11CE;
    address signer;
    function setUp() public { verifier = new EIP191Verify(); signer = vm.addr(signerPk); }
    function _sign(string memory message) internal view returns (bytes memory) {
        bytes32 digest = verifier.getEthSignedMessageHash(verifier.getMessageHash(message));
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(signerPk, digest);
        return abi.encodePacked(r, s, v);
    }
    function testMessageHashMatchesKnownVector() public view {
        assertEq(verifier.getMessageHash("Hello Faizy"), bytes32(0x7828bafb3bd214fee07cdfbc89ad59953c99f11e57ba73c138ec4bfda080c88a));
        assertEq(verifier.getEthSignedMessageHash(verifier.getMessageHash("Hello Faizy")), bytes32(0x56675bcb485879a0fd45d27e22f47dc9ad1923261e3ab5615d4042d68252d3b6));
    }
    function testVerifyValidSignature() public view {
        assertTrue(verifier.verify(signer, "Hello Faizy", _sign("Hello Faizy")));
    }
    function testRecoverSigner() public view {
        bytes32 digest = verifier.getEthSignedMessageHash(verifier.getMessageHash("Hello Faizy"));
        assertEq(verifier.recoverSigner(digest, _sign("Hello Faizy")), signer);
    }
    function testChangedWordFailsVerification() public view {
        bytes memory sig = _sign("Hello Faizy");
        assertFalse(verifier.verify(signer, "Hello World", sig));
    }
    function testWrongSignerFails() public view {
        assertFalse(verifier.verify(vm.addr(0xB0B), "Hello Faizy", _sign("Hello Faizy")));
    }
    function testSplitSignatureRejectsBadLength() public {
        vm.expectRevert(bytes("invalid signature length"));
        verifier.splitSignature(hex"1234");
    }
}
