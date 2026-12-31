# CCIP-028 mainnet-fork simulations (stxer)

> The book is the pool book ([spec](../SPEC-ccd015-pool-book.md)). The book sims run deposits, the weekly clear and claims;
> `stxer-ccd015-pool-bots.mjs` runs both bots (`bots/redeem-arb.mjs`, `bots/claim-bot.mjs`);
> `stxer-ccd015-pool-costs.mjs` measures the execution cost of `clear` and `claim-many` with all
> 50 pools non-empty.

Every run forks the Stacks mainnet tip on [stxer](https://stxer.xyz), deploys the repository's
developer pay, vault, book and proposal, in that order (checked against [`tests/source-hashes.json`](../tests/source-hashes.json):
developer pay `04b3dd37…`, vault `ebb88f4e…`, book `1ed60807…`, proposal `c1871389…`) and moves no real funds. The vault
runs against the LIVE Jing stack it binds: `markets-sbtc-stx-jing-v6-5` and
`swap-router-sbtc-stx-jing-v6-1` (deployed bytes pinned; nothing of Jing is redeployed).

```sh
npm ci
npm run sim                                   # all 23 runs, 2 at a time; logs in simulations/.logs/
node simulations/run.mjs zest sweep           # only the scripts whose name matches
```

Deploys carry no Clarity version (stxer 0.13): a fork of an Epoch 4.0 block deploys the sources
as Clarity 6, a fork from Bitcoin block 979,500 on as Clarity 7, as the chain itself would. A
stxer session stays in the epoch of its starting block, so the Clarity 7 runs need a 4.1 tip.

Needs only network access: Hiro's public API (`STACKS_API_URL` overrides) and signed Pyth Lazer
updates from the public faktory-dao route (`PYTH_API_KEY` uses Pyth directly). Shared code:
`_env.mjs` (node, pins, Lazer), `_router-v6.mjs` (live router v6-1), `_ccip028-fork.mjs` (CCIP-028
executed through the real DAO), `_vault-live-v6-5.mjs` / `_jing-live-v6-5.mjs` (vault harnesses).

## Current contracts (2026-12-31)

**1,843/1,844 checks** in 23 runs on the sources in `tests/source-hashes.json` (book `1ed60807…`, vault `ebb88f4e…`, developer pay
`04b3dd37…`, proposal `c1871389…`), on forks in Epoch 4.1; 22 runs pass. The activation run deploys from the real deployer address.
The Zest leg fails one check on live pool liquidity: it expects pool u3 to hold no sBTC, and it now holds about 2. In `results/`, only the activation report is from this run; the others are from 2026-12-21.

Other asks on Jing can be at the vault's price and ahead of it. The coverage, fixes and maker-spread runs have a taker
buy those first ([`_asks-ahead.mjs`](_asks-ahead.mjs)), and in the happy path the taker comes back for the rest.

| Flow | Checks | Mainnet fork |
| --- | --- | --- |
| **The deployed contracts, for signalers**: signals, the real rewards, the first weekly clear ([outcome](../README-ccip028-signalers.md)). Not in `npm run sim`: it runs only until the real activation | 41/41 | [stxer](https://stxer.xyz/simulations/mainnet/6a8b90a663e838d265975b515b1c5450) |
| CCIP-028 activation (it shuts off the earlier deployment), a vault cycle and the first weekly clear | 80/80 | [stxer](https://stxer.xyz/simulations/mainnet/11247ffe7af1147e9d2d22c2e4ace3c9) |
| CCIP-028 DAO recall of the vault's sBTC | 43/43 | [stxer](https://stxer.xyz/simulations/mainnet/97f9d9f9a6b1a9e4c4e81338a1433cd8) |
| Book par check | 27/27 | [stxer](https://stxer.xyz/simulations/mainnet/05a6f02b6e61422a23d368e08d0c433f) |
| Book: one week, five sellers in five pools | 110/110 | [stxer](https://stxer.xyz/simulations/mainnet/e40e2235ebe44b7b9c701bb62eda7564) |
| Low-P attack on the old book (474ef66) and this one | 106/106 | [stxer](https://stxer.xyz/simulations/mainnet/9a486088bad39b6e95afd9acfdc8c59f) |
| Bots | 40/40 | [stxer](https://stxer.xyz/simulations/mainnet/1161b2c1bc992ff3b7f89a5902214ecc) |
| Book costs at the worst case: 180 reads for a full clear, 305 for `claim-many` | 239/239 | [stxer](https://stxer.xyz/simulations/mainnet/3e6e0220eef39802d811c84e80ec9f73) |
| Book and proposal negative paths | 51/51 | [stxer](https://stxer.xyz/simulations/mainnet/052be69f934e6f1037f837b3fa0d9121) |
| Book: DAO recall of its STX | 38/38 | [stxer](https://stxer.xyz/simulations/mainnet/35391b9357cda66ae842d17fffe961dd) |
| Vault: when funding restarts the window | 116/116 | [stxer](https://stxer.xyz/simulations/mainnet/a33c0e187b20d17df20e98ac9bebed6a), [stxer](https://stxer.xyz/simulations/mainnet/f51c9e73e4c211588dce09fd40c493a8), [stxer](https://stxer.xyz/simulations/mainnet/8e3f27cf480d38ce23bf5798ed17808c), [stxer](https://stxer.xyz/simulations/mainnet/4bbf87bdf0e14e7a0e7a6e2a5c8541f7) |
| Vault: stale or high-rebate Lazer updates | 31/31 | [stxer](https://stxer.xyz/simulations/mainnet/f18bdf5aec1bc5ecac5d2139740110cc) |
| Vault: DAO `sweep` | 44/44 | [stxer](https://stxer.xyz/simulations/mainnet/4b9ad62f50a7d796fd899e87435683de) |
| Vault coverage | 114/114 | [stxer](https://stxer.xyz/simulations/mainnet/ef3d5dc73e50110b0c1cd90b76af5cbc) |
| Vault happy path, from the staking contract's real rewards (`forward-rewards`) | 60/60 | [stxer](https://stxer.xyz/simulations/mainnet/b2acac3fc3f15119e7b941c5080e9091) |
| Vault parked on a full book | 174/174 | [stxer](https://stxer.xyz/simulations/mainnet/c561a8097883cd2c6a7d8ac7728aa8ab) |
| Vault clock without keys | 96/96 | [stxer](https://stxer.xyz/simulations/mainnet/f88e66996a235283eda937153134bc6d) |
| Vault Pyth fee budget; with a fee, 1-sat top-ups cost the vault nothing | 77/77 | [stxer](https://stxer.xyz/simulations/mainnet/e02e26f22902a55740dd974e3d64a3fd) |
| Vault maker spread | 57/57 | [stxer](https://stxer.xyz/simulations/mainnet/ab3987b47d696289f3e3fabdda172dfd) |
| Vault negative paths | 131/131 | [stxer](https://stxer.xyz/simulations/mainnet/265396f451fe02d03449cd72f82b80e6) |
| Vault emergency sale on DIA | 42/42 | [stxer](https://stxer.xyz/simulations/mainnet/6249bd2fe3009e7db8b7e335e0200a6a) |
| Vault emergency sale on the native RFQ price | 41/41 | [stxer](https://stxer.xyz/simulations/mainnet/13bf6dd89fb0856009fb4477973aa27d) |
| **Vault: Zest leg. Fails on live liquidity** | 32/33 | [stxer](https://stxer.xyz/simulations/mainnet/b9020b6422ca00fa520d4452232618fa) |
| Vault fixes | 94/94 | [stxer](https://stxer.xyz/simulations/mainnet/dcbbbcad5d6a21046f0fe95691565739) |

## Rerun of the book runs (2026-12-27)

The book now keeps one record per fill instead of P and S (`e5d148e9…`, see the
[spec](../SPEC-ccd015-pool-book.md)), so its eight runs were repeated: **682/682 checks**. The vault runs
below were not; the vault is unchanged. The result files in `results/` are still those of the 2026-12-21
runs.

| Flow | Checks | Mainnet fork |
| --- | --- | --- |
| CCIP-028 activation, a vault cycle and the first weekly clear | 71/71 | [stxer](https://stxer.xyz/simulations/mainnet/64e6a113c40d119e08cb8a41b9cd47d0) |
| Book par check | 27/27 | [stxer](https://stxer.xyz/simulations/mainnet/d76702658a7833a321e2967df35c041b) |
| Book: one week, five sellers in five pools | 110/110 | [stxer](https://stxer.xyz/simulations/mainnet/4efd83b95c7b16b4d0f4ce9db888bfc4) |
| Low-P attack on the old book (474ef66) and this one | 106/106 | [stxer](https://stxer.xyz/simulations/mainnet/0c2b1c656fee19819c85660b78e0b3e6) |
| Bots | 40/40 | [stxer](https://stxer.xyz/simulations/mainnet/b10b078510184c6b9b17d8fa09e571e7) |
| Book costs at the worst case: 233 reads for a full clear, 305 for `claim-many` | 239/239 | [stxer](https://stxer.xyz/simulations/mainnet/0596012714cdc18ea2364bc8293c0f12) |
| Book and proposal negative paths | 51/51 | [stxer](https://stxer.xyz/simulations/mainnet/17c9115c003f82c1c17e8ca4a74d7550) |
| Book: DAO recall of its STX | 38/38 | [stxer](https://stxer.xyz/simulations/mainnet/fd5a80dc0e7fc1a990dd7a6a86901aeb) |

## Rerun for PR 16 (2026-12-23; the product/sum book)

**1,799/1,811 checks** in 23 runs with the vault deployed before the book; 21 runs pass. The activation
and the one-week book run used book `e76bb7e5…`; the others used book `0fc80774…`, which
differs only in a comment. The other two fail on live pool liquidity, and fail the same checks on the
sources before PR 16 on the same day ([Zest leg](https://stxer.xyz/simulations/mainnet/0a2b103c8a108b10eca8946431d1e6d2),
[fixes](https://stxer.xyz/simulations/mainnet/18aa4001dd4a2405996b57c65fb9ba11)).
The result files in `results/` are still those of the 2026-12-21 runs below.

| Flow | Checks | Mainnet fork |
| --- | --- | --- |
| CCIP-028 activation, a vault cycle and the first weekly clear | 71/71 | [stxer](https://stxer.xyz/simulations/mainnet/c46e3236e19bac769b9d5e621a28c4ad) |
| CCIP-028 DAO recall of the vault's sBTC | 43/43 | [stxer](https://stxer.xyz/simulations/mainnet/60ec5cd9fd2670c404277932816b4350) |
| Book par check | 27/27 | [stxer](https://stxer.xyz/simulations/mainnet/bf16af67ffa6729d9b40edd57f3f827d) |
| Book: one week, five sellers in five pools; a developer proposes a post-quantum address | 110/110 | [stxer](https://stxer.xyz/simulations/mainnet/0a79a19c6bf8b8c6655e2d2559b4f5f7) |
| Low-P attack (the old book is now the real 474ef66 source) | 107/107 | [stxer](https://stxer.xyz/simulations/mainnet/df1d5afdbc7235d52af61299d7682b6a) |
| Bots | 40/40 | [stxer](https://stxer.xyz/simulations/mainnet/af1ba272a0799db9e8dbc830cdf6621f) |
| Book costs at the worst case: 283 reads for a full clear, 356 for `claim-many` | 239/239 | [stxer](https://stxer.xyz/simulations/mainnet/a8c666865edfa69397efb5e1d8b6faf9) |
| Book and proposal negative paths | 51/51 | [stxer](https://stxer.xyz/simulations/mainnet/0ecb7bf93caa0d4feab7d757306c75e7) |
| Book: DAO recall of its STX | 38/38 | [stxer](https://stxer.xyz/simulations/mainnet/232b589895f8fd687f0a901c515cfa77) |
| Vault: when funding restarts the window | 116/116 | [stxer](https://stxer.xyz/simulations/mainnet/11399417ba55dea56c2554f43faa6178), [stxer](https://stxer.xyz/simulations/mainnet/25beffc217222effa9ee6232233953c8), [stxer](https://stxer.xyz/simulations/mainnet/6ee5d4c9af0c61571e9097f93f649ae9), [stxer](https://stxer.xyz/simulations/mainnet/a49967ac1d694ba322a4828c52abaa9e) |
| Vault: stale or high-rebate Lazer updates | 31/31 | [stxer](https://stxer.xyz/simulations/mainnet/654bbe7fb1c31bcd8521131d3bd70338) |
| Vault: DAO `sweep` | 44/44 | [stxer](https://stxer.xyz/simulations/mainnet/69828961757e4edf2beb1ef5b4183cb5) |
| Vault coverage | 113/113 | [stxer](https://stxer.xyz/simulations/mainnet/4ffe7de27cae6c7c9fac5b9caa3e52af) |
| Vault happy path | 55/55 | [stxer](https://stxer.xyz/simulations/mainnet/7e319349a849c0345e89d9df96a97724) |
| Vault parked on a full book | 174/174 | [stxer](https://stxer.xyz/simulations/mainnet/ff64ca3deb5acc9397db4f9eb222c199) |
| Vault clock without keys | 96/96 | [stxer](https://stxer.xyz/simulations/mainnet/cfdf9d0eb506ff171acb2fb601e08975) |
| Vault Pyth fee budget | 65/65 | [stxer](https://stxer.xyz/simulations/mainnet/900d14d42d58dc4417da08a27e318f5b) |
| Vault maker spread | 59/59 | [stxer](https://stxer.xyz/simulations/mainnet/7c7fb7b57e07b6669e21abfcce9b155a) |
| Vault negative paths | 123/123 | [stxer](https://stxer.xyz/simulations/mainnet/a535442bca0538b44735806b55fbf9fb) |
| Vault emergency sale on DIA | 42/42 | [stxer](https://stxer.xyz/simulations/mainnet/f2857cc38c369e91dd42f0a9ad16a6bf) |
| Vault emergency sale on the native RFQ price | 41/41 | [stxer](https://stxer.xyz/simulations/mainnet/07101d3bc2424967603c25bd411ff06b) |
| **Vault: Zest leg. Fails on live liquidity** | 32/33 | [stxer](https://stxer.xyz/simulations/mainnet/d4d125afc4312930a6c62849c14b2c92) |
| **Vault fixes. The L-1 partial sale fails on live liquidity** | 82/93 | [stxer](https://stxer.xyz/simulations/mainnet/7b3363ade4313175c5ed9e2508add4dd) |

## Results (2026-12-21; sources before PR 16, 35b5d38)

**1,799/1,802 checks** in 23 runs; 22 runs pass. The Zest leg fails on live mainnet liquidity (below), not on the sources.

| Flow | Checks | Mainnet fork | Report |
| --- | --- | --- | --- |
| **CCIP-028 activation, a vault cycle and the first weekly clear**: 3 real approvers execute the proposal (ccd013 turned off); 100k sats rest on Jing, the window elapses, reclaim, router-swap, fuel the book; a 100k MIA deposit in pool 49 waits through the freeze, the clear buys it at 51% of par and sends it to the developer-pay contract (`pay-devs` refused before vesting), a stranger's `claim-for` pays the seller | 71/71 | [stxer](https://stxer.xyz/simulations/mainnet/53cf991a099f85a3dbe6de06b5f6b6aa) | [result.json](results/ccip028-activation/result.json) |
| CCIP-028 DAO recall of the vault's sBTC (bounty mw4761) | 43/43 | [stxer](https://stxer.xyz/simulations/mainnet/183ec6bbef27c64d0d72e02f9264839c) | [result.json](results/ccip028-recall-fix/result.json) |
| Book par check: 2,042.49 STX per 1M MIA from independent reads; pool prices at par | 26/26 | [stxer](https://stxer.xyz/simulations/mainnet/22d025f1d713eae36a086d68c08bc436) | [stx-par-check.json](results/ccd015/stx-par-check.json) |
| **Book: one week, five sellers in five pools**: exact refusals, a bait contract's `move` aborted by deny-mode post-conditions (a move sends the MIA out and back), moves with the seller's MIA post-conditions, the freeze, a late deposit, one uniform price (pool 20) matching the bots' local clearing rule, a pro-rata marginal pool, the MIA sent to the developer-pay contract, a recall that leaves sellers' STX, one `claim-many` for everyone, a withdrawal in epoch 2 | 103/103 | [stxer](https://stxer.xyz/simulations/mainnet/19c6944bab613c53dcea2476a8e3f4ec) | [result.json](results/ccd015-pool-book/result.json) |
| **Low-P attack** (found in the PR 15 audit bounty), on two books side by side: five weeks of clears that each leave 1 micro-MIA in pool 0, then a 1M MIA sale. Without the fix P falls to 146 and the seller is paid 0 STX; with it P stays above 1e9 and they are paid 2,042.49 STX. The attack costs about 5.78 STX | 106/106 | [stxer](https://stxer.xyz/simulations/mainnet/c2aae930f4cec568fa3d95d1458eb649) | [result.json](results/ccd015-pool-low-p/result.json) |
| **Bots**: `redeem-arb` waits for the freeze, buys MIA on ALEX and deposits one pool under a rival (pool 6 vs 5), taking the whole 3,000 STX; `claim-bot` clears and pays with `claim-many`; the arbitrage gain equals the plan | 40/40 | [stxer](https://stxer.xyz/simulations/mainnet/412e6e7ff7b2356cb0980ac4cd885b58) | [result.json](results/ccd015-pool-bots/result.json) |
| **Book costs at the worst case**: 50 fresh sellers with real MIA, one in every pool. A clear that fills all 50 pools costs 277 reads and 107 writes (runtime 872k), 0.92% of the tenure's read limit and its largest share; `claim-many` for 50 sellers 356 reads and 151 writes, 1.19%; an empty clear 71 reads, 0.24%; a deposit 0.05%. Matches simnet (`tests/book/costs.test.ts`) within 1 read | 239/239 | [stxer](https://stxer.xyz/simulations/mainnet/0af0775dc0587d34b2db092412dbe537) | [result.json](results/ccd015-pool-costs/result.json) |
| Book and proposal negative paths (exact error codes, nothing moves) | 51/51 | [stxer](https://stxer.xyz/simulations/mainnet/c99ed113448cd1dbdf829827935b08f3) | [ccd015-ccip028-negatives.json](results/coverage-negatives/ccd015-ccip028-negatives.json) |
| Book: DAO recall of its STX to the rewards treasury (mining treasury unchanged) | 38/38 | [stxer](https://stxer.xyz/simulations/mainnet/74e47aec07c651ddc5d3e193a24cef35) | [result.json](results/ccd015-dao-recall-stx/result.json) |
| Vault: when funding restarts the window (bounty mw4761 H2), 4 forks | 116/116 | [A](https://stxer.xyz/simulations/mainnet/bd78cd6e83d02c6ffdad3289aa0e9b97), [B](https://stxer.xyz/simulations/mainnet/bdfe530a06fab5e2d170aed351468a5a), [C](https://stxer.xyz/simulations/mainnet/e16970d9a52362609f8345badce3769c), [D](https://stxer.xyz/simulations/mainnet/fa72adfc6628e2256219d5fd82762c88) | [result.json](results/ccd016-window-restart/result.json) |
| Vault: stale or high-rebate Lazer updates refused by router-swap | 31/31 | [stxer](https://stxer.xyz/simulations/mainnet/97ce899f2731531e1ca0ccb4b37fd38e) | [result.json](results/ccd016-router-stale/result.json) |
| **Vault: DAO `sweep`** of sBTC and STX to the rewards treasury; refused for non-DAO callers; empty sweep | 44/44 | [stxer](https://stxer.xyz/simulations/mainnet/d59251a31b300dd4a27ffbfa5656035e) | [result.json](results/ccd016-sweep/result.json) |
| **Vault: Zest leg on router v6-1** (pool u3). **Fails on today's mainnet:** it assumes pool u3 holds no sBTC and that bin -784 holds the mid; the live pool has moved. Live state, not the book or the vault | 30/33 | [stxer](https://stxer.xyz/simulations/mainnet/b69ddc97d66d3f43e8e9504173e8885d) | [zest-leg.json](results/ccd016-v2/zest-leg.json) |
| Vault coverage (every entry point and guard) | 113/113 | [stxer](https://stxer.xyz/simulations/mainnet/64f8f5df020411e48d3d011c889c7331) | [coverage.json](results/ccd016-v2/coverage.json) |
| Vault happy path: three windows (sold out by a taker; reclaimed and router-swapped; rests again) | 55/55 | [stxer](https://stxer.xyz/simulations/mainnet/ecfb57d3b18a861dde42156e2e2b6632) | [happy-path.json](results/ccd016-v2/happy-path.json) |
| Vault parked on a full book, DAO reclaim, readmit, reclaim and sale | 174/174 | [stxer](https://stxer.xyz/simulations/mainnet/c93a20f2d4191d16da3e0ad99c36b80a) | [parked.json](results/ccd016-v2/parked.json) |
| Vault clock without keys, DIA escape hatch, dust line | 96/96 | [stxer](https://stxer.xyz/simulations/mainnet/2db2b2b4af1e514c812cf4092c40e740) | [clock-keyless.json](results/ccd016-v2/clock-keyless.json) |
| Vault fixes: partial router sale and u16047, market dust at close-batch, router allowance (the L-1 partial sale needs the live pools exhausted by the whale fixture; on some days they absorb the whole sale inside the floor and the check cannot run) | 93/93 | [stxer](https://stxer.xyz/simulations/mainnet/9b7846ff1c5835e7574be5d47bbd98d4) | [fixes.json](results/ccd016-v2/fixes.json) |
| Vault Pyth fee budget | 65/65 | [stxer](https://stxer.xyz/simulations/mainnet/00c6d529be9860d6f6054f2683d6eb95) | [pyth-fee.json](results/ccd016-v2/pyth-fee.json) |
| Vault maker spread (rests at mid + 1 bp ahead of a 20 bp maker) | 59/59 | [stxer](https://stxer.xyz/simulations/mainnet/c832705b518763ee5be809c3b74c1710) | [maker-spread.json](results/ccd016-v2/maker-spread.json) |
| Vault negative paths (exact error codes, nothing moves) | 123/123 | [stxer](https://stxer.xyz/simulations/mainnet/f0f4ca8efbbb872e8a0d8bf1400123bf) | [ccd016-v2-negatives.json](results/coverage-negatives/ccd016-v2-negatives.json) |
| Vault emergency sale on DIA (incl. a split that sells nothing: u16050) | 42/42 | [stxer](https://stxer.xyz/simulations/mainnet/58192ad312603b11970b4a1f2d3fc34e) | [emergency-dia.json](results/ccd016-v2/emergency-dia.json) |
| Vault emergency sale on the native RFQ price | 41/41 | [stxer](https://stxer.xyz/simulations/mainnet/b2379af7a782f77c9c848edb7f6fe487) | [emergency-native.json](results/ccd016-v2/emergency-native.json) |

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
- **Zest pool u3** has no STX at the market price. zest-leg adds 5,000 STX to the bin at the mid
  (or the bin above when the mid's bin would pay under the vault's floor after Zest's 0.3% fee).
- **clock-keyless** uses the DIA band-off proposal from citycoins/protocol `628f949`
  (not part of CCIP-028), inlined in the script.

## Findings on today's mainnet

- **Zest pool u3 is not usable yet.** It exists (x = sBTC, y = wstx). On 2026-12-31 it holds about
  2 sBTC, but no STX in the bin at the mid: a quote for 20,000 sats fills nothing, and a fallback
  venue sells them. On 2026-12-21, with dust in the bin, the quote was 2 sats in for 4 uSTX out: then
  the router's min-out refuses the leg (`u3002`) and the whole split reverts, even with a fallback
  venue. No funds move in either case. Until the pool has STX, a keeper should pass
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
| ccd015-redemption-book-mia-stx | 574/744 (77.2%) | 419/458 (91.5%) | 40 / 34 / 4 | [TRACE-COVERAGE-ccd015-redemption-book-mia-stx.md](TRACE-COVERAGE-ccd015-redemption-book-mia-stx.md) |
| ccd015-dev-pay-mia | 7/34 (20.6%) | 6/20 (30.0%) | 0 / 2 / 5 | [TRACE-COVERAGE-ccd015-dev-pay-mia.md](TRACE-COVERAGE-ccd015-dev-pay-mia.md) |
| ccip028-activate-mia-fair-redemption | 41/48 (85.4%) | 32/32 (100.0%) | 2 / 15 / 0 | [TRACE-COVERAGE-ccip028-activate-mia-fair-redemption.md](TRACE-COVERAGE-ccip028-activate-mia-fair-redemption.md) |

A partial branch is mostly a guard whose fail arm no fork run reaches; each report lists them by
line. The local suites (`npm test`, `npm run coverage`) exercise those arms. The developer pay
vests at Bitcoin block 1,006,600, past every fork, so the forks reach its `pay-devs` only for the
refusal before that block; the payout is tested in simnet (`tests/book/book.test.ts`).

The review history (earlier vault revisions, Jing versions and their runs, bounty findings) is in
[citycoins/protocol#92](https://github.com/citycoins/protocol/pull/92).
