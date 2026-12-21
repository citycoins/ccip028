# CCIP-028 mainnet-fork simulations (stxer)

> **Branch `feat/book-pools`:** the book is the pool-book prototype
> ([spec](../SPEC-ccd015-pool-book.md)). The book sims run deposits, the weekly clear and claims;
> `stxer-ccd015-pool-bots.mjs` runs both bots (`bots/redeem-arb.mjs`, `bots/claim-bot.mjs`);
> `stxer-ccd015-pool-costs.mjs` measures the execution cost of `clear` and `claim-many` with all
> 50 pools non-empty.

Every run forks the Stacks mainnet tip on [stxer](https://stxer.xyz), deploys the repository's
developer pay, book, vault and proposal (checked against [`tests/source-hashes.json`](../tests/source-hashes.json):
developer pay `bf7bd7f6…`, book `66bc78fe…`, vault `c300ab4a…`, proposal `a6adb9a7…`) and moves no real funds. The vault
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

## Results (all sims 2026-12-21; current sources)

**1,794/1,797 checks** in 23 runs; 22 runs pass. The Zest leg fails on live mainnet liquidity (below), not on the sources.

| Flow | Checks | Mainnet fork | Report |
| --- | --- | --- | --- |
| **CCIP-028 activation, a vault cycle and the first weekly clear**: 3 real approvers execute the proposal (ccd013 turned off); 100k sats rest on Jing, the window elapses, reclaim, router-swap, fuel the book; a 100k MIA deposit in pool 49 waits through the freeze, the clear buys it at 51% of par and sends it to the developer-pay contract (`pay-devs` refused before vesting), a stranger's `claim-for` pays the seller | 71/71 | [stxer](https://stxer.xyz/simulations/mainnet/ff7f4ad3957cca1f463cdc1943b917ab) | [result.json](results/ccip028-activation/result.json) |
| CCIP-028 DAO recall of the vault's sBTC (bounty mw4761) | 43/43 | [stxer](https://stxer.xyz/simulations/mainnet/5760df30ecf9e7218c501c8499dfbda9) | [result.json](results/ccip028-recall-fix/result.json) |
| Book par check: 2,042.49 STX per 1M MIA from independent reads; pool prices at par | 26/26 | [stxer](https://stxer.xyz/simulations/mainnet/00d661fb80dd28e1ad7b0e7b43d5ff3e) | [stx-par-check.json](results/ccd015/stx-par-check.json) |
| **Book: one week, five sellers in five pools**: exact refusals, the freeze, a late deposit, one uniform price (pool 20) matching the bots' local clearing rule, a pro-rata marginal pool, the MIA sent to the developer-pay contract, a recall that leaves sellers' STX, one `claim-many` for everyone, a withdrawal in epoch 2 | 98/98 | [stxer](https://stxer.xyz/simulations/mainnet/99ca5634349bb1283fc01c80e4f902a3) | [result.json](results/ccd015-pool-book/result.json) |
| **Low-P attack** (found in the PR 15 audit bounty), on two books side by side: five weeks of clears that each leave 1 micro-MIA in pool 0, then a 1M MIA sale. Without the fix P falls to 146 and the seller is paid 0 STX; with it P stays above 1e9 and they are paid 2,042.49 STX. The attack costs about 5.78 STX | 106/106 | [stxer](https://stxer.xyz/simulations/mainnet/46b1acd1d6fc348b4e7bc41dab3104a7) | [result.json](results/ccd015-pool-low-p/result.json) |
| **Bots**: `redeem-arb` waits for the freeze, buys MIA on ALEX and deposits one pool under a rival (pool 6 vs 5), taking the whole 3,000 STX; `claim-bot` clears and pays with `claim-many`; the arbitrage gain equals the plan | 40/40 | [stxer](https://stxer.xyz/simulations/mainnet/8012ddc06d76655680369f69143e3f3a) | [result.json](results/ccd015-pool-bots/result.json) |
| **Book costs at the worst case**: 50 fresh sellers with real MIA, one in every pool. A clear that fills all 50 pools costs 277 reads and 107 writes (runtime 872k), 0.92% of the tenure's read limit and its largest share; `claim-many` for 50 sellers 356 reads and 151 writes, 1.19%; an empty clear 71 reads, 0.24%; a deposit 0.05%. Matches simnet (`tests/book/costs.test.ts`) within 1 read | 239/239 | [stxer](https://stxer.xyz/simulations/mainnet/69b75eddc1997322b666e46314b60d52) | [result.json](results/ccd015-pool-costs/result.json) |
| Book and proposal negative paths (exact error codes, nothing moves) | 51/51 | [stxer](https://stxer.xyz/simulations/mainnet/a55926a3b8d12026005a7d3658ab9451) | [ccd015-ccip028-negatives.json](results/coverage-negatives/ccd015-ccip028-negatives.json) |
| Book: DAO recall of its STX to the rewards treasury (mining treasury unchanged) | 38/38 | [stxer](https://stxer.xyz/simulations/mainnet/1c2b57b264e14eacb42ebd6657075d5f) | [result.json](results/ccd015-dao-recall-stx/result.json) |
| Vault: when funding restarts the window (bounty mw4761 H2), 4 forks | 116/116 | [A](https://stxer.xyz/simulations/mainnet/0164d4ec8235bc7b1f02ca650eefce39), [B](https://stxer.xyz/simulations/mainnet/d5c307c55b73df977eef798718f00502), [C](https://stxer.xyz/simulations/mainnet/bf75fb1ee5c6b6709cf4d725b34dca52), [D](https://stxer.xyz/simulations/mainnet/0c2915b99426b03262781ebb14a7a0a3) | [result.json](results/ccd016-window-restart/result.json) |
| Vault: stale or high-rebate Lazer updates refused by router-swap | 31/31 | [stxer](https://stxer.xyz/simulations/mainnet/494d006febfed9f26df238a3a53a6e52) | [result.json](results/ccd016-router-stale/result.json) |
| **Vault: DAO `sweep`** of sBTC and STX to the rewards treasury; refused for non-DAO callers; empty sweep | 44/44 | [stxer](https://stxer.xyz/simulations/mainnet/fc703ac5069429ffd53c70f491415a9a) | [result.json](results/ccd016-sweep/result.json) |
| **Vault: Zest leg on router v6-1** (pool u3). **Fails on today's mainnet:** it assumes pool u3 holds no sBTC and that bin -784 holds the mid; the live pool has moved. Live state, not the book or the vault | 30/33 | [stxer](https://stxer.xyz/simulations/mainnet/2401338bac0e53b90ca8f05149b0ce4e) | [zest-leg.json](results/ccd016-v2/zest-leg.json) |
| Vault coverage (every entry point and guard) | 113/113 | [stxer](https://stxer.xyz/simulations/mainnet/af5b69e9fc970f65c60f12b950a16659) | [coverage.json](results/ccd016-v2/coverage.json) |
| Vault happy path: three windows (sold out by a taker; reclaimed and router-swapped; rests again) | 55/55 | [stxer](https://stxer.xyz/simulations/mainnet/9aacd8845a92fa709c28f56fbd032955) | [happy-path.json](results/ccd016-v2/happy-path.json) |
| Vault parked on a full book, DAO reclaim, readmit, reclaim and sale | 174/174 | [stxer](https://stxer.xyz/simulations/mainnet/534ab9d95876b6057da74ff4f320255b) | [parked.json](results/ccd016-v2/parked.json) |
| Vault clock without keys, DIA escape hatch, dust line | 96/96 | [stxer](https://stxer.xyz/simulations/mainnet/9551781c63e519a4d6add135192faccd) | [clock-keyless.json](results/ccd016-v2/clock-keyless.json) |
| Vault fixes: partial router sale and u16047, market dust at close-batch, router allowance (the L-1 partial sale needs the live pools exhausted by the whale fixture; on some days they absorb the whole sale inside the floor and the check cannot run) | 93/93 | [stxer](https://stxer.xyz/simulations/mainnet/a71f96e3566c5e0193c2f846744bbf6b) | [fixes.json](results/ccd016-v2/fixes.json) |
| Vault Pyth fee budget | 65/65 | [stxer](https://stxer.xyz/simulations/mainnet/f590af8db0569e7ec35c475acdabd12d) | [pyth-fee.json](results/ccd016-v2/pyth-fee.json) |
| Vault maker spread (rests at mid + 1 bp ahead of a 20 bp maker) | 59/59 | [stxer](https://stxer.xyz/simulations/mainnet/98435f05d5d2153d903b5ef16729c3a2) | [maker-spread.json](results/ccd016-v2/maker-spread.json) |
| Vault negative paths (exact error codes, nothing moves) | 123/123 | [stxer](https://stxer.xyz/simulations/mainnet/bf75dc08c75a1dcd61c7ae9a415639b4) | [ccd016-v2-negatives.json](results/coverage-negatives/ccd016-v2-negatives.json) |
| Vault emergency sale on DIA (incl. a split that sells nothing: u16050) | 42/42 | [stxer](https://stxer.xyz/simulations/mainnet/b0581bf7d5e40c802ac1de9bec4c35da) | [emergency-dia.json](results/ccd016-v2/emergency-dia.json) |
| Vault emergency sale on the native RFQ price | 41/41 | [stxer](https://stxer.xyz/simulations/mainnet/7bb6e240a053098fabb8ac2fccc785dc) | [emergency-native.json](results/ccd016-v2/emergency-native.json) |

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
| ccd015-redemption-book-mia-stx | 568/738 (77.0%) | 416/455 (91.4%) | 40 / 31 / 4 | [TRACE-COVERAGE-ccd015-redemption-book-mia-stx.md](TRACE-COVERAGE-ccd015-redemption-book-mia-stx.md) |
| ccd015-dev-pay-mia | 7/34 (20.6%) | 6/20 (30.0%) | 0 / 2 / 5 | [TRACE-COVERAGE-ccd015-dev-pay-mia.md](TRACE-COVERAGE-ccd015-dev-pay-mia.md) |
| ccip028-activate-mia-fair-redemption | 41/48 (85.4%) | 32/32 (100.0%) | 2 / 15 / 0 | [TRACE-COVERAGE-ccip028-activate-mia-fair-redemption.md](TRACE-COVERAGE-ccip028-activate-mia-fair-redemption.md) |

A partial branch is mostly a guard whose fail arm no fork run reaches; each report lists them by
line. The local suites (`npm test`, `npm run coverage`) exercise those arms. The developer pay
vests at Bitcoin block 1,006,600, past every fork, so the forks reach its `pay-devs` only for the
refusal before that block; the payout is tested in simnet (`tests/book/book.test.ts`).

The review history (earlier vault revisions, Jing versions and their runs, bounty findings) is in
[citycoins/protocol#92](https://github.com/citycoins/protocol/pull/92).
