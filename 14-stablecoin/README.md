# Assignment 14 — Stable Coin (Patrick Collins)

**Status: DONE, 50 tests pass (2026-12-07)**

Apna decentralized stablecoin banana: DSCEngine, DAI jaisa system. User WETH/WBTC collateral jama karta hai, uske against dollar-pegged DSC mint karta hai. Koi company nahi, sirf smart contract chalata hai.

## Files

- `DSCEngine.sol`: stablecoin ka engine, collateral, mint, burn, redeem, liquidation.
- `DecentralizedStableCoin.sol`: DSC token (ERC20, mint/burn sirf engine kar sakta hai).
- `libraries/OracleLib.sol`: Chainlink price feed ka stale-check (price 3 ghante se purani ho to revert).

## Design

- 1 DSC = 1 dollar (pegged).
- Over-collateralized: $200 collateral jama karo, $100 DSC mint karo (200%).
- Collateral: WETH aur WBTC, bahar ke assets. Apna token collateral nahi hota. UST ne apna token (LUNA) collateral banaya tha aur doob gaya tha ($40B).
- Price feed: Chainlink batata hai collateral kitne dollar ka hai.
- Health factor: collateral / loan ka ratio. 1 se upar safe, 1 se neeche liquidation.
- Liquidation: health factor 1 se neeche jaye to koi aur tumhara loan chuka kar collateral 10% bonus ke saath le leta hai.
- Numbers: LIQUIDATION_THRESHOLD = 50 (200% over-collateralized), LIQUIDATION_BONUS = 10, MIN_HEALTH_FACTOR = 1e18, PRECISION = 1e18 (DSC ke 18 decimals).
- Trilemma: decentralization + stability + capital efficiency, teeno aik saath nahi milte. DSC ne pehli do chuni, teesri qurban ki.

## Setup (aik dafa)

`foundry-signing` mein Chainlink install karo (OpenZeppelin pehle se hai):

```
forge install smartcontractkit/chainlink-brownie-contracts@1.1.1
```

`remappings.txt` mein ye lines hon:

```
@openzeppelin/contracts/=lib/openzeppelin-contracts/contracts/
@chainlink/contracts/=lib/chainlink-brownie-contracts/contracts/
```

Note: Patrick ke original code mein ReentrancyGuard ka purana import tha (`security/ReentrancyGuard.sol`). Yahan OZ v5 wala path hai (`utils/ReentrancyGuard.sol`), taake foundry-signing (OZ v5.4.0) mein chale. Do aur fix bhi OZ v5 ke liye hain: pragma `0.8.19` ki jagah `^0.8.19` (OZ v5 ko 0.8.20+ chahiye), aur DSC constructor mein `Ownable(msg.sender)` (OZ v5 mein owner dena zaroori hai).

## Run karna

1. `DSCEngine.sol` aur `DecentralizedStableCoin.sol` ko `foundry-signing` ke `src/` mein copy karo, `libraries/OracleLib.sol` ko `src/libraries/` mein copy karo.
2. `forge build` chalao.
3. Full test ke liye Patrick ka repo use karo, usme 50 tests hain (unit + fuzz + invariant), sab pass hote hain: `git clone https://github.com/Cyfrin/foundry-defi-stablecoin-f23` phir `forge test`.

Kaise kaam karta hai: Deposit (WETH/WBTC jama karo), Mint (collateral ke against DSC), Price feed (Chainlink se dollar price), Liquidation (collateral gir jaye to system khud bech de), Redeem/Burn (DSC wapas do, collateral wapas lo). Sone (PAXG) par bhi yehi tareeqa lagta hai, PAXG collateral banao, DSC mint karo.

Sir ko batane ke liye (2 lines): DSCEngine mein user ETH/BTC collateral jama kar ke dollar-pegged DSC mint karta hai. System over-collateralized hai, health factor 1 se neeche jaye to liquidation ho jati hai, isi se peg bachta hai.
