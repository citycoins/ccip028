# CCIP-028 mainnet-fork simulations (stxer)

Every run forks the Stacks mainnet tip on [stxer](https://stxer.xyz), deploys the repository's
book, vault and proposal (checked against [`tests/source-hashes.json`](../tests/source-hashes.json):
book `06d81b88…`, vault `c300ab4a…`, proposal `bd21cc2c…`) and moves no real funds. The vault
runs against the LIVE Jing stack it binds: `markets-sbtc-stx-jing-v6-5` and
`swap-router-sbtc-stx-jing-v6-1` (deployed bytes pinned; nothing of Jing is redeployed).

The runs in [`deployed/`](deployed/README.md) deploy nothing. They use the book, vault and proposal
as deployed on mainnet by `SP287ZSWRHF9NJEM0RE4SC5E9X6MVQCA8DTTQCC1P` and execute the deployed proposal.

```sh
npm ci
npm run sim                                   # all 21 runs, 2 at a time; logs in simulations/.logs/
node simulations/run.mjs zest sweep           # only the scripts whose name matches
```

Deploys carry no Clarity version (stxer 0.13): a fork of an Epoch 4.0 block deploys the sources
as Clarity 6, a fork from Bitcoin block 979,500 on as Clarity 7, as the chain itself would. A
stxer session stays in the epoch of its starting block, so the Clarity 7 runs need a 4.1 tip.

Needs only network access: Hiro's public API (`STACKS_API_URL` overrides) and signed Pyth Lazer
updates from the public faktory-dao route (`PYTH_API_KEY` uses Pyth directly). Shared code:
`_env.mjs` (node, pins, Lazer), `_router-v6.mjs` (live router v6-1), `_ccip028-fork.mjs` (CCIP-028
executed through the real DAO), `_vault-live-v6-5.mjs` / `_jing-live-v6-5.mjs` (vault harnesses).

## Results (2026-12-10, current sources)

**1,568/1,568 checks** in 21 runs.

| Flow | Checks | Mainnet fork | Report |
| --- | --- | --- | --- |
| **CCIP-028 activation and full cycle**: 3 real approvers execute the proposal; 100k sats rest on Jing, the window elapses, reclaim, router-swap (232.77 STX), fuel the book, a 100k MIA offer crosses for 100 STX and burns from the real supply | 50/50 | [stxer](https://stxer.xyz/simulations/mainnet/8e9aa4f7122f5cb1d3fc894b5105cfdf) | [result.json](results/ccip028-activation/result.json) |
| CCIP-028 DAO recall of the vault's sBTC (bounty mw4761) | 40/40 | [stxer](https://stxer.xyz/simulations/mainnet/5116c7b39f09829de5bece68daf42e02) | [result.json](results/ccip028-recall-fix/result.json) |
| Book par check: 2,042.49 STX per 1M MIA from independent reads | 25/25 | [stxer](https://stxer.xyz/simulations/mainnet/eb0dc9f4af8215e2aa6f1f9108c42ba8) | [stx-par-check.json](results/ccd015/stx-par-check.json) |
| Book coverage: offer lifecycle, par gates, crossing, burn, pause, DAO setters; 50-offer book, eviction, cheapest-first fill | 270/270 | [phase 1](https://stxer.xyz/simulations/mainnet/0ad24189cd04090e6334e8cdba1e6b0b), [phase 2](https://stxer.xyz/simulations/mainnet/f3127bec0100a0f5704db270e4a739b0) | [stx-coverage.json](results/ccd015/stx-coverage.json) |
| Book and proposal negative paths (exact error codes, nothing moves) | 52/52 | [stxer](https://stxer.xyz/simulations/mainnet/5fdce0b328332752814b70051aaf82f8) | [ccd015-ccip028-negatives.json](results/coverage-negatives/ccd015-ccip028-negatives.json) |
| Book: changing a partly filled offer (bounty mw4761) | 30/30 | [stxer](https://stxer.xyz/simulations/mainnet/18b69382392602972b0b189df19a17e0) | [result.json](results/ccd015-change-offer-partial/result.json) |
| Book: DAO recall of its STX to the rewards treasury | rerun pending | [stxer](https://stxer.xyz/simulations/mainnet/870edb895043b0725a07629c25a3d85a) | [result.json](results/ccd015-dao-recall-stx/result.json) |
| Vault: when funding restarts the window (bounty mw4761 H2), 4 forks | 104/104 | [A](https://stxer.xyz/simulations/mainnet/8e119c297680632361ca4a3d8c8fb92a), [B](https://stxer.xyz/simulations/mainnet/dea122dc63cab50712003f5856356a9d), [C](https://stxer.xyz/simulations/mainnet/04d6785a065d1eacf95a350e4227a452), [D](https://stxer.xyz/simulations/mainnet/2a6ff42c35b14805603be4871f8ab2f5) | [result.json](results/ccd016-window-restart/result.json) |
| Vault: stale or high-rebate Lazer updates refused by router-swap | 28/28 | [stxer](https://stxer.xyz/simulations/mainnet/eddfcf221c23976fea8b77393bed7ec8) | [result.json](results/ccd016-router-stale/result.json) |
| **Vault: DAO `sweep`** of sBTC and STX to the rewards treasury; refused for non-DAO callers; empty sweep | 41/41 | [stxer](https://stxer.xyz/simulations/mainnet/96bf03182eeb5862216c4b8a2079cafc) | [result.json](results/ccd016-sweep/result.json) |
| **Vault: Zest leg on router v6-1** (pool u3): empty pool behaviour, then a seeded bin fills the vault's Zest slice and a Zest + DLMM split | 33/33 | [stxer](https://stxer.xyz/simulations/mainnet/16c74c7a0f0f152c25ad533936b49a35) | [zest-leg.json](results/ccd016-v2/zest-leg.json) |
| Vault coverage (every entry point and guard) | 113/113 | [stxer](https://stxer.xyz/simulations/mainnet/f8bc55bc28c32ef3a0354dd7e8931d07) | [coverage.json](results/ccd016-v2/coverage.json) |
| Vault happy path: three windows (sold out by a taker; reclaimed and router-swapped; rests again) | 55/55 | [stxer](https://stxer.xyz/simulations/mainnet/86cdcbc55e54581beb25275964f341d0) | [happy-path.json](results/ccd016-v2/happy-path.json) |
| Vault parked on a full book, DAO reclaim, readmit, reclaim and sale | 174/174 | [stxer](https://stxer.xyz/simulations/mainnet/d5e6d4a46d5a76950ceb18487b1d7fa5) | [parked.json](results/ccd016-v2/parked.json) |
| Vault clock without keys, DIA escape hatch, dust line | 96/96 | [stxer](https://stxer.xyz/simulations/mainnet/42a918e5a10ad7ddd9d4b6b01431f72a) | [clock-keyless.json](results/ccd016-v2/clock-keyless.json) |
| Vault fixes: partial router sale and u16047, market dust at close-batch, router allowance | 93/93 | [stxer](https://stxer.xyz/simulations/mainnet/6a8f9c458de59360d6e20acf9da8222b) | [fixes.json](results/ccd016-v2/fixes.json) |
| Vault Pyth fee budget | 65/65 | [stxer](https://stxer.xyz/simulations/mainnet/40dbf05f54fd1a6720d6c012184c176d) | [pyth-fee.json](results/ccd016-v2/pyth-fee.json) |
| Vault maker spread (rests at mid + 1 bp ahead of a 20 bp maker) | 59/59 | [stxer](https://stxer.xyz/simulations/mainnet/5fdca96567f2dbec6f483fbabb974315) | [maker-spread.json](results/ccd016-v2/maker-spread.json) |
| Vault negative paths (exact error codes, nothing moves) | 123/123 | [stxer](https://stxer.xyz/simulations/mainnet/fc4d0bee09c5b37684ba70f7aeaef965) | [ccd016-v2-negatives.json](results/coverage-negatives/ccd016-v2-negatives.json) |
| Vault emergency sale on DIA (incl. a split that sells nothing: u16050) | 42/42 | [stxer](https://stxer.xyz/simulations/mainnet/7a8a111b062ca0981c4e8f23f3165358) | [emergency-dia.json](results/ccd016-v2/emergency-dia.json) |
| Vault emergency sale on the native RFQ price | 41/41 | [stxer](https://stxer.xyz/simulations/mainnet/55076bc9b5bf7cf980f8d5f74b00f2ba) | [emergency-native.json](results/ccd016-v2/emergency-native.json) |

## Fixtures

Each script lists its fixtures in its header and report. In short:

- **Senders** are unsigned simulated senders, including the real DAO approvers and token holders.
- **DAO.** The CCIP-028 flows (`_ccip028-fork.mjs`, the book sims, the vault negatives) run the
  proposal and every test proposal through the real `ccd001-direct-execute` with 3 real
  approvers: no patch, no `var-set`. The vault harnesses (`stxer-ccd016-v2-*`, zest-leg) patch
  `base-dao` (SetContractCode) so `is-extension` is true for the vault and a proxy that plays a
  passed proposal.
- **Funding.** Real sBTC and STX holders transfer into the treasury, the vault or the pool.
- **Prices.** Real signed Pyth Lazer updates, newer than the fork clock; DIA is pushed from its
  real updater with the same prices. After the fork advances blocks, keeper settles fetch a fresh
  update (a settle needs a price newer than the order, `u1032`).
- **Live book.** When a scenario needs a counterparty the live book lacks today, a real holder
  places it: maker-spread adds the 20 bp pegged ask when `jing-buy-stx-20-v2` is empty; parked
  sends one newcomer per live maker whose limit is off the price (the market parks those first).
- **Zest pool u3** holds no liquidity on mainnet. zest-leg adds 5,000 STX to the bin at the mid
  (or the bin above when the mid's bin would pay under the vault's floor after Zest's 0.3% fee).
- **clock-keyless** uses the DIA band-off proposal from citycoins/protocol `628f949`
  (not part of CCIP-028), inlined in the script.

## Findings on today's mainnet

- **Zest pool u3 is not usable yet.** It exists (x = sBTC, y = wstx) but holds only dust. A Zest
  slice with the mid's tick partly fills at a junk price (a quote of 20,000 sats returns 2 sats in
  for 4 uSTX out), so the router's min-out refuses the leg (`u3002`) and the whole split reverts,
  even with a fallback venue. No funds move. Until the pool has liquidity, a keeper should pass
  `zest u0`, or a Zest slice with an empty tick list (then the fallback venue sells it; without a
  fallback the split fails with `u16050` and keeps the cooldown).
- **Pool 3 ticks are mirrored.** Its bin price is sats per uSTX, so the bin holding the mid is
  `-(zest-tick mid) - 1` (−775 at ~2,230 uSTX/sat), and a vault sale walks the ticks upward.
- **Live book state moves.** The rung `jing-buy-stx-20-v2` was empty and a live maker's limit
  was off the price; the scripts now handle both instead of assuming them.

## Trace coverage

`trace-coverage.mjs` reads the stxer debug trace of every transaction in these runs and reports
expression, line and branch coverage of each contract, counting only deployments of the exact
pinned bytes:

| Contract | Expressions | Function-body lines | Branches (full / partial / never reached) | Report |
| --- | --- | --- | --- | --- |
| ccd016-swap-vault-mia-v2 | 627/757 (82.8%) | 492/492 (100.0%) | 83 / 36 / 0 | [TRACE-COVERAGE-ccd016-swap-vault-mia-v2.md](TRACE-COVERAGE-ccd016-swap-vault-mia-v2.md) |
| ccd015-redemption-book-mia-stx | 330/450 (73.3%) | 214/241 (88.8%) | 35 / 18 / 1 | [TRACE-COVERAGE-ccd015-redemption-book-mia-stx.md](TRACE-COVERAGE-ccd015-redemption-book-mia-stx.md) |
| ccip028-activate-mia-fair-redemption | 39/46 (84.8%) | 29/29 (100.0%) | 2 / 14 / 0 | [TRACE-COVERAGE-ccip028-activate-mia-fair-redemption.md](TRACE-COVERAGE-ccip028-activate-mia-fair-redemption.md) |

A partial branch is mostly a guard whose fail arm no fork run reaches; each report lists them by
line. The local suites (`npm test`, `npm run coverage`) exercise those arms.

The review history (earlier vault revisions, Jing versions and their runs, bounty findings) is in
[citycoins/protocol#92](https://github.com/citycoins/protocol/pull/92).
