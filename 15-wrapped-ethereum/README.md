# Wrapped Ethereum (WETH)

ETH is not an ERC20 token, so DeFi protocols cannot handle it the same way they handle other tokens. WETH solves this: you deposit ETH and receive WETH, an ERC20 token backed 1:1 by the ETH locked in this contract. Withdrawing burns your WETH and returns your ETH.

## Functions

- `deposit()` — send ETH, receive the same amount of WETH.
- `receive()` — sending ETH directly to the contract also deposits it.
- `withdraw(wad)` — burn WETH, receive the same amount of ETH back.
- `totalSupply()` — always equals the ETH balance of the contract.
- Standard ERC20: `balanceOf`, `allowance`, `approve`, `transfer`, `transferFrom`.

## Tests

Foundry tests in `test/WETHTest.t.sol` cover deposit, withdraw, receive, events, transfers, allowances, revert cases, and a fuzz test for deposit/withdraw.

Run them with:

```bash
forge install foundry-rs/forge-std --no-commit
forge test
```
