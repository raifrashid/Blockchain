# Custom Cross-Chain Bridge

This assignment builds a simple burn-and-mint token bridge without Chainlink.
The same `BridgeToken` contract is deployed on the source and destination
chains. A trusted backend relayer connects the two sides.

## How it works

1. The owner deploys `BridgeToken` and `SourceBridge` on the source chain,
   then calls `sourceToken.setBridge(address(sourceBridge))`.
2. The owner allowlists a destination chain with
   `sourceBridge.setDestinationChainAllowed(chainId, true)`.
3. A user calls `bridgeTokens(amount, destinationChainId, recipient)`.
   `SourceBridge` burns the user's source-chain tokens, assigns the next
   transfer ID, and emits:

   ```solidity
   TokensBurned(transferId, sender, recipient, amount, destinationChainId)
   ```

4. The backend waits for the source transaction to confirm, reads the
   `TokensBurned` event, and checks that the destination chain and amount are
   correct.
5. On the destination chain, the authorized relayer calls
   `mintFromBridge(transferId, recipient, amount)`.
6. `DestinationBridge` marks that transfer ID as processed before minting the
   same amount to the recipient and emits `TokensMinted`.

The destination token and bridge are wired the same way:
`destinationToken.setBridge(address(destinationBridge))`.

## Replay protection

Every source transfer receives a unique, increasing transfer ID.
`DestinationBridge.processedTransfers[transferId]` is set to `true` before
minting. If the backend retries the same relay, or anyone tries to reuse the
ID, `mintFromBridge` reverts with `DestinationBridge__AlreadyProcessed`.
Therefore, one confirmed burn can mint destination tokens only once.

Only the configured relayer can call `mintFromBridge`. Only the configured
bridge contract can mint or burn its chain's `BridgeToken`.

## Backend relay on testnets

A production-style testnet backend would:

- subscribe to `TokensBurned` events from `SourceBridge`;
- wait for enough source-chain confirmations;
- persist the transfer ID so restarts do not lose or duplicate work;
- submit `mintFromBridge` from the authorized relayer wallet on the
  destination chain; and
- treat an `AlreadyProcessed` revert as proof that the transfer was already
  completed.

This is a trusted-relayer design: users must trust the backend to relay only
real, confirmed burns and to remain available. It demonstrates the bridge
mechanics, but it is not a trustless bridge.

## Tests

The Foundry tests simulate two chains with separate token and bridge
deployments. They cover the full burn-and-mint flow, replay rejection,
non-relayer rejection, destination-chain allowlisting, zero amount/recipient
checks, independent sequential transfer IDs, and bridge-only token mint/burn.

Install dependencies and run the tests:

```bash
forge install foundry-rs/forge-std --no-commit --no-git
forge install OpenZeppelin/openzeppelin-contracts --no-commit --no-git
forge test
```
