# Chainlink CCIP Token Bridge

Send ERC20 test tokens from one chain to another using Chainlink's Cross-Chain Interoperability Protocol (CCIP), and trace the transfer by its CCIP `messageId`.

## How it works

1. On the source chain, the user approves `CCIPSender` for the token amount and calls `sendTokens(destinationChainSelector, receiver, token, amount)`.
2. `CCIPSender` builds a CCIP `EVM2AnyMessage`: the destination `TokenReceiver` contract as `receiver`, the final recipient address encoded in `data`, the token amount in `tokenAmounts`, LINK as the `feeToken`, and a 200,000 gas limit in `extraArgs`.
3. It asks the CCIP Router for the fee with `getFee`, checks its LINK balance covers the fee, approves the Router for the fee and the token amount, and calls `ccipSend`. The returned `messageId` is emitted in the `TokensSent` event — this is the ID used to trace the transfer.
4. On the destination chain, the CCIP Router delivers the tokens to `TokenReceiver` and calls `ccipReceive`. Only the Router may call it. The receiver records the `messageId`, source chain selector, and sender, decodes the final recipient from `data`, forwards the tokens, and emits `TokensReceived`.

Destination chains must be allowlisted (`allowlistDestinationChain`) and have a destination receiver configured (`setDestinationReceiver`), following Chainlink's CCIP example pattern.

## Local tests vs real testnets

The real CCIP contracts live in a separate Chainlink package, so this assignment vendors minimal local interfaces (`src/libraries/Client.sol`, `src/interfaces/IRouterClient.sol`) that match the public CCIP API shape, plus a `MockCCIPRouter` for local tests. The mock charges a fixed LINK fee, pulls the tokens, delivers them to the receiver contract, and calls `ccipReceive` in the same transaction, simulating the cross-chain delivery locally.

On a real testnet (for example Ethereum Sepolia as the source chain):

- Deploy `CCIPSender` pointing at the official CCIP Router address for that network (see the Chainlink CCIP documentation for router addresses and chain selectors; Sepolia's chain selector is `16015286601757825753`), and deploy `TokenReceiver` on the destination chain pointing at that chain's CCIP Router.
- Fund `CCIPSender` with testnet LINK to pay CCIP fees, allowlist the destination chain selector, and set the destination receiver address.
- The user approves the token and calls `sendTokens`. Unlike the local mock, real CCIP delivery is asynchronous: the source transaction returns a `messageId`, and the tokens arrive on the destination chain after CCIP finalizes the message.
- Trace the transfer by pasting the `messageId` into the CCIP explorer (https://ccip.chain.link) to follow it from the source transaction to the recipient's destination balance.

Note: with real CCIP, only tokens supported by CCIP token pools on the chosen lane can be bridged; the local `BridgeToken` (BTT) is for the mock-based tests.

## Contracts

- `src/CCIPSender.sol` — source-chain sender, pays fees in LINK.
- `src/CCIPReceiver.sol` — `CCIPReceiver` base (only-Router guard) and `TokenReceiver`.
- `src/BridgeToken.sol` — test ERC20 (also used as the local LINK stand-in).
- `src/libraries/Client.sol`, `src/interfaces/IRouterClient.sol` — minimal vendored CCIP types/interface.
- `test/mocks/MockCCIPRouter.sol` — local CCIP Router mock.
- `test/ChainlinkCCIP.t.sol` — full bridge flow, non-allowlisted chain revert, insufficient LINK fee revert, only-Router `ccipReceive` guard.

## Run the tests

```bash
forge install foundry-rs/forge-std --no-commit --no-git
forge install OpenZeppelin/openzeppelin-contracts --no-commit --no-git
forge test
```
