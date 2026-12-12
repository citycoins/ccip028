# Tests

All suites test the current production sources, pinned in
[`source-hashes.json`](source-hashes.json):

| Contract | SHA-256 |
| --- | --- |
| `contracts/extensions/ccd015-redemption-book-mia-stx.clar` | `ca029d9f…` |
| `contracts/extensions/ccd016-swap-vault-mia-v2.clar` | `c300ab4a…` |
| `contracts/proposals/ccip028-activate-mia-fair-redemption.clar` | `d0424324…` |
| `contracts/rungs/mia-rung.clar` | `89625bad…` |
| `contracts/rungs/mia-rung-dispatch.clar` | `bdde659c…` |

A changed contract fails every build until its pin is updated there.

The generated projects compile everything as **Clarity 7 in Epoch 4.1**, what mainnet deploys
from Bitcoin block 979,500 (test proposals deployed by the tests too; stand-ins for older
mainnet contracts keep their version and deploy in Epoch 4.0). The fuzz projects build the
same way (Rendezvous 1.2.0).

## Run

```sh
npm ci
npm test             # all Clarinet SDK suites (builds the projects first)
npm run test:costs   # the same with cost tracking (receipts carry costs; catches cost-limit failures)
npm run coverage     # merged coverage from the last `npm test`; fails if a reachable rung/dispatch/proposal branch is missed
npm run check        # clarinet check of every generated project (needs the clarinet CLI)
npm run fuzz:book    # Rendezvous: book invariants
npm run fuzz:vault   # Rendezvous: vault invariants, then vault properties
```

`npm run test:activation`, `test:book`, `test:vault` and `test:rungs` run one suite.
Files run one at a time across all projects (`fileParallelism: false` at the
root of `vitest.config.ts`): suites that share a generated project otherwise
race on its deployment plan.
`tests/fuzz/run.sh <book|vault> <invariant|test> [seed] [runs]` picks seed and
run count (defaults 20261105, 1000).

## Suites

| Suite | Files | What it covers |
| --- | --- | --- |
| activation | [`activation/activation.test.ts`](activation/activation.test.ts) (12) | CCIP-028 (min-deposit 100k MIA, rungs 10k) through the real base-dao / ccd001-direct-execute / rewards treasury (mainnet requirements): who may execute, 3-of-5 signals, sunset, replay, atomic rollback, funding → swap → book → burn, DAO recalls, a non-extension contract relaying the vault's DAO-only calls (refused for any signer) |
| book | [`book/book.test.ts`](book/book.test.ts) (2) | every book function and branch (coverage gate): 432-burn-block (3-day) cross delay, 2-block cross cooldown, 2-block offer age (`fillable?`), 40 regular slots with a seated rung still entering a full book; partly filled offers below the minimum |
| rungs | [`rungs/`](rungs) (12) | simnet ports of the stxer rung sims (`simulations/stxer-mia-rung*.mjs`), same scenarios and checks: see below |
| vault | [`vault/harness.test.ts`](vault/harness.test.ts) (27) | when funding restarts the window (bounty mw4761 H2, incl. the 72-sat dust line), rejecting updates with an elevated taker rebate, Zest split legs (v6-1 route), split fallback venue |
| | [`vault/runtime.test.mjs`](vault/runtime.test.mjs) (1) | one long walk through every vault entry point and guard |
| vault unit | [`vault/unit/dust-allowance-sweep.test.ts`](vault/unit/dust-allowance-sweep.test.ts) (19) | dust line (3/36/71/72 sats, 73 rejected), router allowance `amount + 2 × min-x` (exact boundary, one sat over rolls back), splits that sell nothing (`u16050`, cooldown kept), `sweep` |
| | [`vault/unit/lifecycle.test.ts`](vault/unit/lifecycle.test.ts) (15) | setter authority and caps, patience vs elapsed phase, DIA fallback, fuel, recall, take chunking, DAO reclaim |
| | [`vault/unit/properties.test.ts`](vault/unit/properties.test.ts) (6) | Rendezvous-generated inputs, 2 seeds × 500 runs (`RV_RUNS`): dust/close, config bounds, sweep |
| fuzz book | [`fuzz/book/invariants.clar`](fuzz/book/invariants.clar) | 7 invariants: sorted, bounded, one offer per owner, entries in range, MIA and STX conserved, burns match the token |
| fuzz vault | [`fuzz/vault/harness.clar`](fuzz/vault/harness.clar) | 16 invariants (floors, patience, STX/sBTC destinations and conservation, fees, fuel, clock, treasury flows incl. `sweep`, config, resting peg) and 10 properties (router/split/DIA/take floors, placement, recall, funding clock incl. the real-batch restart, fee payer, fuel, patience); expected values come from the settings and constants, not the vault's own helpers |

## Layout

```
tests/
  source-hashes.json  pinned production sources
  build.py            builds the generated projects into tests/.build/<project>
  lib/sources.py      reads pinned sources; writes Clarinet projects
  harness/            the shared local world: build.py + fixtures/ (Jing v6 market,
                      router, oracles, sBTC/MIA ledgers, DAO, treasury, book sellers)
  activation/         build.py (harness + DAO from mainnet) and the activation test
  rungs/              world.ts (activation project + DAO bootstrap + funded holders)
                      and one test file per stxer rung sim
  book/               book test (harness project)
  vault/              vault tests on the harness; unit/ = vault against minimal mocks
  fuzz/               run.sh; book/ and vault/ Rendezvous harnesses
  coverage.py         merges the LCOV reports
```

Generated projects (`harness`, `activation`, `vault-unit`, `fuzz-book`,
`fuzz-vault`), logs and reports go to `tests/.build/` (ignored).

## Worlds and what they don't cover

- **harness** — the production book, vault, 10 rungs (`mia-rung-<bps>-v1`,
  one source) and dispatch, unchanged except for their
  dependency principals: an adapted Jing v6 market (6 seats, v6-5 entry points
  and rebate getter added), a router mock that sells at the oracle mid and
  records the call, and mocks for sBTC/wSTX, MIA, DIA, native price, Pyth
  Lazer, the DAO and the rewards treasury.
- **activation** — the harness, but base-dao, ccd001-direct-execute and
  ccd002-treasury-mia-rewards-v3 are Clarinet requirements loaded from mainnet
  (fresh state at their mainnet principals). sBTC stays local so it can be minted.
- **rungs** — the activation world. CCIP-028 runs through the real base-dao
  and Direct Execute (bootstrapped with a far sunset, as on mainnet, since the
  tests mine past the 432-block delay and then execute more proposals). MIA
  is the strict mock ledger; X, Y, Z and two more members are simnet wallets
  minted 20M MIA each, plus a 100B MIA idle supply that brings par near
  mainnet's order (~0.002 uSTX per micro-MIA). The 40 regular sellers that
  fill the book are the harness's `mock-book-seller-*` contracts, not real
  holders.
- **vault unit** — the vault against small mocks in `vault/unit/mocks`; the
  router mock refunds and re-pulls sBTC to exercise the allowance exactly.
- **fuzz vault** — the complete deployed `markets-sbtc-stx-jing-v6-5`
  (`fuzz/vault/upstream`, hash-checked), an adversarial v6-1 router mock that
  ignores per-leg minimums, and a fee-charging Lazer oracle. The vault's DAO
  gate accepts the deployer or a harness flag.
- **fuzz book** — the book alone; DAO gate = deployer, minimum deposit 1000
  micro-MIA, mining treasury = an unfunded address.

None of these test the real swap router, AMM liquidity, signed Pyth updates or
live mainnet state; the stxer simulations in `simulations/` do (see the root
README for their status).

## Rung tests vs the stxer sims

| Test | Sim | stxer checks | simnet checks |
| --- | --- | --- | --- |
| `rungs/mia-rung.test.ts` | `stxer-mia-rung.mjs` | 80 | 64 |
| `rungs/mia-rung-edges.test.ts` (4 tests) | `stxer-mia-rung-edges.mjs` | 78 | 102 |
| `rungs/mia-rung-partial.test.ts` | `stxer-mia-rung-partial.mjs` | 51 | 35 |
| `rungs/mia-rung-paused.test.ts` | `stxer-mia-rung-paused.mjs` | 62 | 45 |
| `rungs/mia-rung-rescale.test.ts` | `stxer-mia-rung-rescale.mjs` | 58 | 40 |
| `rungs/mia-rung-dust.test.ts` | `stxer-mia-rung-dust.mjs` | 56 | 41 |
| `rungs/mia-rung-donations.test.ts` | `stxer-mia-rung-donations.mjs` | 53 | 36 |
| `rungs/mia-rung-rescale4.test.ts` | `stxer-mia-rung-rescale4.mjs` | 60 | 41 |
| `rungs/mia-rung-offer-age.test.ts` | `stxer-mia-rung-offer-age.mjs` | 46 | 30 |

The stxer counts include one check per deployed contract (17 to 19); simnet
deploys at load, so those checks drop out. Edges runs each of its 4 sections
on a fresh world, so setup checks (init, signals) repeat. Every scenario and
assertion is kept; tolerances are unchanged. Simnet and stxer differ only in
the world, not in contract behavior: par (mock treasury/supply instead of
mainnet), holders (minted wallets and seller contracts instead of real
addresses), the STX funder (`transferSTX` instead of `sim-stx-send`), and
the dispatch non-rung case (the book passed as a rung fails the trait check at
call time in simnet; the sim only asserted it is not `(ok u1000000)`).
