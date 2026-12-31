# CCD016 swap vault v2: sBTC rewards to STX, nobody holds a key

`ccd016-swap-vault-mia-v2.clar` (sha256 `5d380a6a…`, pinned in `tests/source-hashes.json`)
holds MiamiCoin's sBTC rewards and does two things with them: sells them for STX and sends the
STX to the ccd015 redemption book, or returns the sBTC to the rewards treasury. No other
destination exists. A caller never chooses the price: a signed Pyth Lazer update, verified by
the Jing market, gives the mid, and the vault refuses to act unless DIA agrees within
`dia-band-bps`. The contract header explains the design in full.

## Bindings

| What | Principal |
| --- | --- |
| STX destination | `.ccd015-redemption-book-mia-stx` (same deployer, deployed after the vault) |
| sBTC source and only sBTC destination | `SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.ccd002-treasury-mia-rewards-v3` |
| DAO | `SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.base-dao` |
| Maker venue and price oracle | `SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.markets-sbtc-stx-jing-v6-5` |
| Taker router (Jing book, Zest CLMM pool 3, Bitflow DLMM and XYK, Velar) | `SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.swap-router-sbtc-stx-jing-v6-1` |
| Price sanity check | `SP1G48FZ4Y7JY8G2Z0N51QTCYGBQ6F4J43J77BQC0.dia-oracle` (and the RFQ native band for the DIA-only emergency split) |

## Lifecycle

1. **Funding.** `fund-from-treasury` (anyone, no arguments) pulls the treasury's whole sBTC
   balance. It opens a batch and starts a window of `window-blocks` burn blocks when the vault
   is empty (at most `ROUTER_SLACK_SATS` = 72 sats and nothing on the market), has no clock,
   has an elapsed window holding only dust, or the funding brings at least
   `MIN_RESTART_SATS` (500,000) and at least what the vault already holds. Otherwise the sBTC
   joins the running batch.
2. **Patience (window open).** `jing-place` (anyone) rests the sBTC on the market as a pegged
   ask at mid + `maker-spread-bps`, with a floor of mid × (1 − `leeway-bps`). The market
   reprices it every settlement; under the floor the ask is off, not filled at the floor.
   Nothing can sell the vault under the mid while the window is open. To an ask that is there
   already, `jing-place` adds 10,000 sats or more (`MIN_TOP_UP_SATS`, `u16051` otherwise): each
   call costs the oracle fee once Pyth charges one, so 1-sat top-ups could drain the vault's STX.
   Less waits for more sBTC, or for the end of the window.
3. **Liquidation (window elapsed).** `jing-reclaim` (anyone) brings the deposit home.
   `router-swap` (anyone) sells one chunk (at most `max-chunk-sats`) through the router at
   mid × (1 − `slippage-bps`), once per `router-cooldown-blocks`. The sale must sell all but
   72 sats of the chunk (`u16047` otherwise). The caller's update must be at most 30 s old,
   so the vault pays the market's base rebate only (`u16048`).
4. **Exit.** `fuel-fair-book` (anyone) sends all STX to the book. `close-batch` (anyone)
   clears the clock of an empty vault and reclaims market dust first.

## Who can call what

| Caller | Functions |
| --- | --- |
| Anyone | `fund-from-treasury`, `jing-place`, `jing-reclaim`, `router-swap`, `fuel-fair-book`, `close-batch`, read-onlys |
| DAO (base-dao or an enabled extension, i.e. a proposal) | `jing-refloor`, `jing-take`, `router-swap-split` (manual split incl. Zest ticks), `router-swap-split-dia` (no-Pyth emergency, DIA or native price), `dao-reclaim`, `dao-recall-sbtc`, `sweep` (retire the vault: sBTC and STX to the rewards treasury, and the clock stops), the setters below |
| Nobody | the price, the destinations |

A split that sells nothing fails with `ERR_NOTHING_SOLD` (`u16050`) and keeps the cooldown.

## Settings

| Setting | Default | Cap | CCIP-028 sets |
| --- | --- | --- | --- |
| `window-blocks` | 288 | 1,008 | 288 |
| `leeway-bps` | 500 | 1,000 | 1,000 |
| `slippage-bps` | 100 | 1,000 | 100 |
| `max-chunk-sats` | 1,000,000 | 100,000,000 | 1,000,000 |
| `maker-spread-bps` | 1 | 50 | 1 |
| `dia-band-bps` (0 = off) | 1,000 | 5,000 | 1,000 |
| `router-cooldown-blocks` | 1 | 144 | 1 |
| `no-pyth-slippage-bps` | 1,000 | 5,000 | 1,000 |
| `pyth-fee-budget` (uSTX) | 0 | 10,000,000 | 0 |

Every setter prints an event with its name and the new value.

## Verification

- Local: `npm run test:vault` (see [tests/README.md](../../tests/README.md)), fuzzing with
  `npm run fuzz:vault`.
- Mainnet fork: the `stxer-ccd016-*` runs in
  [simulations/README-ccip028-simulations.md](../../simulations/README-ccip028-simulations.md),
  and expression and branch coverage from their traces in
  [simulations/TRACE-COVERAGE-ccd016-swap-vault-mia-v2.md](../../simulations/TRACE-COVERAGE-ccd016-swap-vault-mia-v2.md).

The review history (bounties, findings, earlier revisions and their runs) is in
[citycoins/protocol#92](https://github.com/citycoins/protocol/pull/92).
