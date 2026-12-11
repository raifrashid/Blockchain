// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;
import {Test} from "forge-std/Test.sol";
import {TransferWithAuthorizationToken} from "../src/TransferWithAuthorizationToken.sol";
contract TransferWithAuthorizationTokenTest is Test {
    TransferWithAuthorizationToken token;
    uint256 holderPk = 0xA11CE;
    address holder; address recipient; address relayer;
    bytes32 nonce = bytes32(uint256(1));
    uint256 value = 100 ether;
    function setUp() public {
        holder = vm.addr(holderPk); recipient = makeAddr("recipient"); relayer = makeAddr("relayer");
        vm.prank(holder);
        token = new TransferWithAuthorizationToken();
        vm.warp(1_000);
    }
    function _digest(address from, address to, uint256 val, uint256 validAfter, uint256 validBefore, bytes32 n) internal view returns (bytes32) {
        bytes32 domainSeparator = keccak256(abi.encode(
            keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)"),
            keccak256(bytes("TransferWithAuthorizationToken")), keccak256(bytes("1")), block.chainid, address(token)
        ));
        bytes32 structHash = keccak256(abi.encode(token.TRANSFER_WITH_AUTHORIZATION_TYPEHASH(), from, to, val, validAfter, validBefore, n));
        return keccak256(abi.encodePacked("\x19\x01", domainSeparator, structHash));
    }
    function _sign(uint256 pk, address from, address to, uint256 val, uint256 validAfter, uint256 validBefore, bytes32 n)
        internal view returns (uint8 v, bytes32 r, bytes32 s) {
        return vm.sign(pk, _digest(from, to, val, validAfter, validBefore, n));
    }
    function testRelayerSubmitsAuthorization() public {
        (uint8 v, bytes32 r, bytes32 s) = _sign(holderPk, holder, recipient, value, 0, 2_000, nonce);
        uint256 holderBefore = token.balanceOf(holder);
        vm.prank(relayer);
        token.transferWithAuthorization(holder, recipient, value, 0, 2_000, nonce, v, r, s);
        assertEq(token.balanceOf(recipient), value);
        assertEq(token.balanceOf(holder), holderBefore - value);
        assertTrue(token.authorizationState(holder, nonce));
    }
    function testReplayReverts() public {
        (uint8 v, bytes32 r, bytes32 s) = _sign(holderPk, holder, recipient, value, 0, 2_000, nonce);
        vm.prank(relayer);
        token.transferWithAuthorization(holder, recipient, value, 0, 2_000, nonce, v, r, s);
        vm.prank(relayer);
        vm.expectRevert(TransferWithAuthorizationToken.AuthorizationAlreadyUsed.selector);
        token.transferWithAuthorization(holder, recipient, value, 0, 2_000, nonce, v, r, s);
    }
    function testExpiredReverts() public {
        (uint8 v, bytes32 r, bytes32 s) = _sign(holderPk, holder, recipient, value, 0, 500, nonce);
        vm.expectRevert(TransferWithAuthorizationToken.AuthorizationExpired.selector);
        token.transferWithAuthorization(holder, recipient, value, 0, 500, nonce, v, r, s);
    }
    function testNotYetValidReverts() public {
        (uint8 v, bytes32 r, bytes32 s) = _sign(holderPk, holder, recipient, value, 2_000, 3_000, nonce);
        vm.expectRevert(TransferWithAuthorizationToken.AuthorizationNotYetValid.selector);
        token.transferWithAuthorization(holder, recipient, value, 2_000, 3_000, nonce, v, r, s);
    }
    function testWrongSignerReverts() public {
        (uint8 v, bytes32 r, bytes32 s) = _sign(0xB0B, holder, recipient, value, 0, 2_000, nonce);
        vm.expectRevert(TransferWithAuthorizationToken.InvalidSignature.selector);
        token.transferWithAuthorization(holder, recipient, value, 0, 2_000, nonce, v, r, s);
    }
    function testTamperedValueReverts() public {
        (uint8 v, bytes32 r, bytes32 s) = _sign(holderPk, holder, recipient, value, 0, 2_000, nonce);
        vm.expectRevert(TransferWithAuthorizationToken.InvalidSignature.selector);
        token.transferWithAuthorization(holder, recipient, value + 1, 0, 2_000, nonce, v, r, s);
    }
    function testCancelAuthorizationBlocksUse() public {
        bytes32 domainSeparator = keccak256(abi.encode(
            keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)"),
            keccak256(bytes("TransferWithAuthorizationToken")), keccak256(bytes("1")), block.chainid, address(token)
        ));
        bytes32 structHash = keccak256(abi.encode(token.CANCEL_AUTHORIZATION_TYPEHASH(), holder, nonce));
        bytes32 digest = keccak256(abi.encodePacked("\x19\x01", domainSeparator, structHash));
        (uint8 cv, bytes32 cr, bytes32 cs) = vm.sign(holderPk, digest);
        token.cancelAuthorization(holder, nonce, cv, cr, cs);
        (uint8 v, bytes32 r, bytes32 s) = _sign(holderPk, holder, recipient, value, 0, 2_000, nonce);
        vm.expectRevert(TransferWithAuthorizationToken.AuthorizationAlreadyUsed.selector);
        token.transferWithAuthorization(holder, recipient, value, 0, 2_000, nonce, v, r, s);
    }
}
