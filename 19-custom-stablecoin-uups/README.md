# Custom Stablecoin Minting Fee + UUPS Upgrade

A collateral-backed stablecoin (CSC, 1 CSC = $1) with a UUPS-upgradeable
engine. Version 1 mints for free; upgrading to Version 2 introduces a flat
**$1 minting fee** paid to the treasury, without moving the proxy address or
disturbing open borrower positions.

## Contracts

- `src/StableCoin.sol` — ERC20 token ("CustomStableCoin", CSC). Only the
  owner (the engine proxy) can mint or burn.
- `src/EngineV1.sol` — UUPS engine, fee-free minting. Users deposit
  collateral, valued through a Chainlink price feed, and mint CSC against it.
  Health factor = (collateral USD value × 50%) / debt, and must stay ≥ 1
  (200% over-collateralized). Supports `depositCollateral`, `mint`, `burn`,
  and `redeemCollateral`.
- `src/EngineV2.sol` — inherits EngineV1 (same storage layout, so collateral
  and debt survive the upgrade) and appends `treasury` + `mintFee`.
  `reinitialize(treasury, mintFee)` runs once via `upgradeToAndCall`.
  Its `mint` records the full debt, sends `amount - mintFee` to the user and
  the flat $1 fee (1e18) to the treasury.

## Upgrade flow

1. Deploy `EngineV1` implementation and an `ERC1967Proxy` pointing to it,
   initializing with the token, collateral, price feed, and owner.
2. Transfer `StableCoin` ownership to the proxy so the engine can mint/burn.
3. Users open positions on V1 (fee-free).
4. Owner deploys `EngineV2` and calls
   `upgradeToAndCall(v2, reinitialize(treasury, 1e18))` on the proxy.
   Same proxy address; positions and health factors are unchanged.
5. Every mint after the upgrade charges the $1 fee to the treasury.

## Tests

`test/CustomStableCoinUUPS.t.sol` verifies: fee-free V1 minting, the upgrade
preserving proxy address/collateral/debt/health factor, the next mint sending
exactly $1 to the treasury, non-owner upgrade rejection, health-factor
reverts in both versions, and burn/redeem after the upgrade.
Collateral price is mocked at $2,000 (`test/mocks/MockV3Aggregator.sol`,
`test/mocks/ERC20Mock.sol`).

## Run

```bash
forge install foundry-rs/forge-std --no-commit --no-git
forge install OpenZeppelin/openzeppelin-contracts --no-commit --no-git
forge install OpenZeppelin/openzeppelin-contracts-upgradeable --no-commit --no-git
forge install smartcontractkit/chainlink-brownie-contracts@1.1.1 --no-commit --no-git
forge test
```
