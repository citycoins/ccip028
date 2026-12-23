# Tests

All suites test the current production sources, pinned in
[`source-hashes.json`](source-hashes.json):

| Contract | SHA-256 |
| --- | --- |
| `contracts/extensions/ccd015-dev-pay-mia.clar` | `3fddf70e…` |
| `contracts/extensions/ccd015-redemption-book-mia-stx.clar` | `757f5795…` |
| `contracts/extensions/ccd016-swap-vault-mia-v2.clar` | `8e7d307a…` |
| `contracts/proposals/ccip028-activate-mia-fair-redemption.clar` | `c3f7a263…` |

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
npm run coverage     # merged coverage of book and vault from the last `npm test`
npm run check        # clarinet check of every generated project (needs the clarinet CLI)
npm run fuzz:book    # Rendezvous: book invariants
npm run fuzz:vault   # Rendezvous: vault invariants, then vault properties
```

`npm run test:activation`, `test:book` and `test:vault` run one suite.
`tests/fuzz/run.sh <book|vault> <invariant|test> [seed] [runs]` picks seed and
run count (defaults 20261105, 1000).

## Suites

| Suite | Files | What it covers |
| --- | --- | --- |
| activation | [`activation/activation.test.ts`](activation/activation.test.ts) (12) | CCIP-028 through the real base-dao / ccd001-direct-execute / rewards treasury (mainnet requirements): who may execute, 3-of-5 signals, sunset, replay, atomic rollback, funding → swap → book → burn, DAO recalls, a non-extension contract relaying the vault's DAO-only calls (refused for any signer) |
| book | [`book/book.test.ts`](book/book.test.ts) (7) | every book line, branch and function (coverage gate): epochs, freeze, pause, uniform-price clearing (full, partial, nothing), claims, recall, P rescale and dust, the smallest par, the first 20M MIA sent to the developer-pay contract and its `pay-devs` (vesting, the split, a single micro-MIA, MIA sent to it directly); regression: 51 sellers cannot crowd out a newcomer or leave in the freeze |
| | [`book/ownerless-mia.test.ts`](book/ownerless-mia.test.ts) (5) | the book with its production dust limits (1 MIA per pool, 1 STX per clear; project `book-real`): MIA that rounding leaves to nobody never sets the price, whether the last seller takes everything, keeps 1 micro-MIA or has not claimed; a last withdrawal moves exactly the seller's MIA; the 1 STX minimum; `preview-clear` counts the vault's STX |
| | [`book/sellerless-pool-dust.test.ts`](book/sellerless-pool-dust.test.ts) (1) | the reporter's test of bounty mxy6oap1 #8, on the fixed book |
| | [`book/costs.test.ts`](book/costs.test.ts) (1) | execution cost at the worst case, all 50 pools non-empty: a clear that fills every pool (under 300 reads and 120 writes: par is read once per walk), the partial and rescale clear, an empty clear and `claim-many` for 50 sellers (under 380 reads and 160 writes: `owed-ustx` is updated once per batch), each under 2% of every epoch 4.x tenure limit (cost tracking always on) |
| vault | [`vault/harness.test.ts`](vault/harness.test.ts) (27) | when funding restarts the window (bounty mw4761 H2, incl. the 72-sat dust line), rejecting updates with an elevated taker rebate, Zest split legs (v6-1 route), split fallback venue |
| | [`vault/runtime.test.mjs`](vault/runtime.test.mjs) (1) | one long walk through every vault entry point and guard |
| vault unit | [`vault/unit/dust-allowance-sweep.test.ts`](vault/unit/dust-allowance-sweep.test.ts) (19) | dust line (3/36/71/72 sats, 73 rejected), router allowance `amount + 2 × min-x` (exact boundary, one sat over rolls back), splits that sell nothing (`u16050`, cooldown kept), `sweep` |
| | [`vault/unit/lifecycle.test.ts`](vault/unit/lifecycle.test.ts) (15) | setter authority and caps, patience vs elapsed phase, DIA fallback, fuel, recall, take chunking, DAO reclaim |
| | [`vault/unit/properties.test.ts`](vault/unit/properties.test.ts) (6) | Rendezvous-generated inputs, 2 seeds × 500 runs (`RV_RUNS`): dust/close, config bounds, sweep |
| fuzz book | [`fuzz/book/invariants.clar`](fuzz/book/invariants.clar) | 9 invariants: MIA and STX conserved (the book's MIA is exactly its pools' plus the leftovers waiting to be burned; `clear` pulls STX from a stand-in vault), MIA nobody owns stays under 1 MIA, developer pay capped (what the book sent = what the developer-pay contract holds + paid out; `rv-pay-devs` reaches its `pay-devs`), nothing stranded in a pool without sellers, sellers' STX covered (balance and positions), positions within pools, burns (bought and ownerless MIA) match the token, state well-formed (epochs 0 blocks, no freeze, so `clear` stays reachable) |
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
  book/               book tests (harness project): behavior and coverage gate, costs; build.py =
                      the harness with the book's production dust limits (`book-real`)
  vault/              vault tests on the harness; unit/ = vault against minimal mocks
  fuzz/               run.sh; book/ and vault/ Rendezvous harnesses
  coverage.py         merges the LCOV reports
```

Generated projects (`harness`, `book-real`, `activation`, `vault-unit`, `fuzz-book`,
`fuzz-vault`), logs and reports go to `tests/.build/` (ignored).

## Worlds and what they don't cover

- **harness** — the production book and vault, unchanged except for their
  dependency principals: an adapted Jing v6 market (6 seats, v6-5 entry points
  and rebate getter added), a router mock that sells at the oracle mid and
  records the call, and mocks for sBTC/wSTX, MIA, DIA, native price, Pyth
  Lazer, the DAO and the rewards treasury.
- **activation** — the harness, but base-dao, ccd001-direct-execute and
  ccd002-treasury-mia-rewards-v3 are Clarinet requirements loaded from mainnet
  (fresh state at their mainnet principals). sBTC stays local so it can be minted.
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
