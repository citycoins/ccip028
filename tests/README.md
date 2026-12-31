# Tests

All suites test the current production sources, pinned in
[`source-hashes.json`](source-hashes.json):

| Contract | SHA-256 |
| --- | --- |
| `contracts/extensions/ccd015-dev-pay-mia.clar` | `43285f0d…` |
| `contracts/extensions/ccd015-redemption-book-mia-stx.clar` | `63d8518e…` |
| `contracts/extensions/ccd016-swap-vault-mia-v2.clar` | `5d380a6a…` |
| `contracts/proposals/ccip028-activate-mia-fair-redemption.clar` | `c1871389…` |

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
npm run coverage     # merged coverage of all four contracts from the last `npm test`
npm run check        # clarinet check of every generated project (needs the clarinet CLI)
npm run fuzz:book    # Rendezvous: book invariants, book properties, then the short build
npm run fuzz:dev-pay # Rendezvous: developer-pay invariant, then its properties
npm run fuzz:vault   # Rendezvous: vault invariants, then vault properties
```

`npm run test:activation`, `test:book` and `test:vault` run one suite.
`tests/fuzz/run.sh <book|book-short|dev-pay|vault> <invariant|test> [seed] [runs]` picks seed and
run count (defaults 20261105, 1000); `book-short` has invariants only.

One line stays uncovered in the report: the proposal's `u28001` guard. The activation suite does
test it, on a second copy of the proposal that it deploys itself, which the report does not count.

## Suites

| Suite | Files | What it covers |
| --- | --- | --- |
| activation | [`activation/activation.test.ts`](activation/activation.test.ts) (14) | CCIP-028 through the real base-dao / ccd001-direct-execute / rewards treasury (mainnet requirements): who may execute, 3-of-5 signals, sunset, replay, atomic rollback, funding → swap → book → burn, DAO recalls, a non-extension contract relaying the vault's DAO-only calls (refused for any signer), shutting off the earlier deployment (its exact mainnet sources in `activation/fixtures`), before and after its own proposal has run |
| book | [`book/book.test.ts`](book/book.test.ts) (7) | every book line, branch and function (coverage gate): epochs, freeze, pause, uniform-price clearing (full, partial, nothing), claims, recall, fills that leave 1 micro-MIA, more than 50 fills to catch up, the smallest par, the first 20M MIA sent to the developer-pay contract and its `pay-devs` (vesting, the split, a single micro-MIA, MIA sent to it directly); regression: 51 sellers cannot crowd out a newcomer or leave in the freeze |
| | [`book/ownerless-mia.test.ts`](book/ownerless-mia.test.ts) (4) | the book with its production dust limits (1 MIA per pool, 1 STX per clear; project `book-real`): MIA that rounding leaves to nobody never sets the price, whether the last seller takes everything, keeps 1 micro-MIA or has not claimed; a last withdrawal moves exactly the seller's MIA; the 1 STX minimum; `preview-clear` counts the vault's STX |
| | [`book/fill-records.test.ts`](book/fill-records.test.ts) (6) | the accounting itself (project `book-real`): a seller who missed 55 fills is refused changes (`u15037`), then paid in two claims exactly what a weekly claimer gets; a sold-out seller joins the same pool again after 52 more fills; fill numbers go on after a pool was emptied; three random runs against exact shares |
| | [`book/differential.test.ts`](book/differential.test.ts) (3) | 160 weeks of random deposits, withdrawals, moves, claims, recalls and clears against a second implementation that applies every fill to every seller at once: the same results, refusals, payments and totals to the micro-unit, with two sellers who fall over 50 fills behind (project `book-real`; `SEEDS=1,2,…` picks other seeds) |
| | [`book/fill-records-adversarial.test.ts`](book/fill-records-adversarial.test.ts) (16) | written without looking at `fill-records.test.ts`, checked from raw storage with its own replay of the fills ([`lib/book-world.ts`](lib/book-world.ts)): twins who claim after every fill or after 49, 50, 51, 99, 100 and 101 get the same; the same owner twice in `claim-many`; pools sold to exactly 0, left and joined again; recalls between fills; par, pause and minimum changes while 70 fills behind; contracts as sellers; 8 billion MIA against 270M STX clears; pools at 1 MIA; random calls with sellers hundreds of fills behind (`SEEDS`, `STEPS`) |
| | [`book/bots-catch-up.test.ts`](book/bots-catch-up.test.ts) (2) | the bots' own planning code with sellers over 50 fills behind: `claim-bot` claims again until they have caught up, `redeem-arb --withdraw` claims before it withdraws (project `book-real`) |
| | [`book/stx-rounding.test.ts`](book/stx-rounding.test.ts) (4) | swarm sw_afpxtya5: sellers of a pool that had almost sold out are paid what a clear spent (they were paid 0), a leftover under 1 MIA locks no STX, and a 495M STX clear does not overflow (project `book-real`) |
| | [`book/refusal-boundaries.test.ts`](book/refusal-boundaries.test.ts) (6) | swarm sw_796r3y5q: the exact limits of the weekly window (a `clear` one block early is refused), the freeze, the notice after a pause, the minimum deposit, 10M MIA per deposit and the 50 pools, each with its error number; a refused call undoes the STX that it paid out or pulled from the vault; a withdrawal while paused in a freeze pays everything (project `book-real`) |
| | [`book/planted-bugs.test.ts`](book/planted-bugs.test.ts) (5) | swarm sw_796r3y5q: five small bugs that all the tests before let through. A new par never moves the close; a late `clear` still opens a whole new week; a pause leaves the close alone, only its end can move it; a top-up has to bring the whole position to the minimum; `claim-many` pays all of 50 owners (project `book-real`) |
| | [`book/sellerless-pool-dust.test.ts`](book/sellerless-pool-dust.test.ts) (1) | the reporter's test of bounty mxy6oap1 #8, on the fixed book |
| | [`book/costs.test.ts`](book/costs.test.ts) (3) | execution cost at the worst case, all 50 pools non-empty: a clear that fills every pool (under 200 reads and 120 writes: each pool and par are read once), a partial and an empty clear and `claim-many` for 50 sellers (under 315 reads and 160 writes: `owed-ustx` is updated once per batch), each under 2% of every epoch 4.x tenure limit; `claim-many` for 50 sellers who each missed 50 fills, under 10%; a clear with the vault's STX makes no market call while no batch is open (cost tracking always on) |
| vault | [`vault/harness.test.ts`](vault/harness.test.ts) (31) | when funding restarts the window (bounty mw4761 H2, incl. the 72-sat dust line), rejecting updates with an elevated taker rebate, Zest split legs (v6-1 route), split fallback venue, `jing-place` adding nothing under 10,000 sats to a resting, parked or pending ask (swarm sw_796r3y5q) |
| | [`vault/runtime.test.mjs`](vault/runtime.test.mjs) (1) | one long walk through every vault entry point and guard |
| vault unit | [`vault/unit/dust-allowance-sweep.test.ts`](vault/unit/dust-allowance-sweep.test.ts) (19) | dust line (3/36/71/72 sats, 73 rejected), router allowance `amount + 2 × min-x` (exact boundary, one sat over rolls back), splits that sell nothing (`u16050`, cooldown kept), `sweep` |
| | [`vault/unit/floor.test.ts`](vault/unit/floor.test.ts) (6) | a router that ignores the minimum it was given: `router-swap`, `router-swap-split` and `router-swap-split-dia` accept a payment at the exact floor and refuse 1 uSTX less (`u16047`, everything undone, cooldown kept), for a full and a partial sale |
| | [`vault/unit/lifecycle.test.ts`](vault/unit/lifecycle.test.ts) (16) | setter authority and caps, patience vs elapsed phase, DIA fallback, fuel, recall, take chunking, DAO reclaim |
| | [`vault/unit/properties.test.ts`](vault/unit/properties.test.ts) (6) | Rendezvous-generated inputs, 2 seeds × 500 runs (`RV_RUNS`): dust/close, config bounds, sweep |
| fuzz book | [`fuzz/book/invariants.clar`](fuzz/book/invariants.clar) | 10 invariants: MIA and STX conserved (the book's MIA is exactly its pools' plus the leftovers waiting to be burned; `clear` pulls STX from a stand-in vault), MIA nobody owns stays under 1 MIA, developer pay capped (what the book sent = what the developer-pay contract holds + paid out; `rv-pay-devs` reaches its `pay-devs`), nothing stranded in a pool without sellers, sellers' STX covered (balance and positions), positions within pools, burns (bought and ownerless MIA) match the token, state well-formed, a pool has exactly the fill records it counts, sellers are not paid too little (what is owed exceeds the positions by rounding only) (epochs 0 blocks, no freeze, so `clear` stays reachable) |
| | [`fuzz/book/properties.clar`](fuzz/book/properties.clar) | 4 properties: a clear does what `preview-clear` showed, at one price, cheapest pools first, within the budget and buying all it reaches; more STX never buys less MIA or lowers the price; a seller's call changes nobody else's position; a claim pays exactly what `get-position` showed, a second one nothing |
| fuzz book-short | [`fuzz/book/short.clar`](fuzz/book/short.clar) | the same 10 invariants and one more (what `get-position` shows follows from the fill records) on a build that applies 3 fills per call instead of 50, so sellers fall behind the limit all the time; in the normal build none ever does |
| fuzz dev-pay | [`fuzz/dev-pay/checks.clar`](fuzz/dev-pay/checks.clar) | 1 invariant (a proposed address is never the current one) and 3 properties: `pay-devs` pays out everything, half each; for each developer, only the current address proposes, only the proposed one confirms, and the other half never changes |
| fuzz vault | [`fuzz/vault/harness.clar`](fuzz/vault/harness.clar) | 16 invariants (floors, patience, STX/sBTC destinations and conservation, fees, fuel, clock, treasury flows incl. `sweep`, config, resting peg) and 10 properties (router/split/DIA/take floors, placement, recall, funding clock incl. the real-batch restart, fee payer, fuel, patience); expected values come from the settings and constants, not the vault's own helpers |
| clairvoyance | [`clairvoyance/`](clairvoyance/README.md) | 14 statements that Clairvoyance proves for one call each: who may change the developers' addresses, the smallest deposit and the vault's settings, within which limits, and that nothing else changes. Not part of `npm test` |

## Layout

```
tests/
  source-hashes.json  pinned production sources
  build.py            builds the generated projects into tests/.build/<project>
  lib/sources.py      reads pinned sources; writes Clarinet projects
  lib/coverage.ts     writes the LCOV report of a test's simnet
  harness/            the shared local world: build.py + fixtures/ (Jing v6 market,
                      router, oracles, sBTC/MIA ledgers, DAO, treasury, book sellers)
  activation/         build.py (harness + DAO from mainnet) and the activation test
  book/               book tests (harness project): behavior and coverage gate, costs; build.py =
                      the harness with the book's production dust limits (`book-real`)
  vault/              vault tests on the harness; unit/ = vault against minimal mocks
  fuzz/               run.sh; book/, dev-pay/ and vault/ Rendezvous harnesses
  clairvoyance/       run.sh, build.py and the statements that Clairvoyance proves
  coverage.py         merges the LCOV reports
```

Generated projects (`harness`, `book-real`, `activation`, `vault-unit`, `fuzz-book`,
`fuzz-book-short`, `fuzz-dev-pay`, `fuzz-vault`, `clairvoyance`), logs and reports go to `tests/.build/` (ignored).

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
  router mock refunds and re-pulls sBTC to exercise the allowance exactly, and
  pays any amount it is told to, to exercise the floors.
- **fuzz vault** — the complete deployed `markets-sbtc-stx-jing-v6-5`
  (`fuzz/vault/upstream`, hash-checked), an adversarial v6-1 router mock that
  ignores per-leg minimums, and a fee-charging Lazer oracle. The vault's DAO
  gate accepts the deployer or a harness flag.
- **fuzz book** — the book alone; DAO gate = deployer, minimum deposit 1000
  micro-MIA, mining treasury = an unfunded address. Par comes out far above the real
  one (up to 100 uSTX per micro-MIA, against about 0.002).
- **fuzz dev-pay** — the developer pay alone, vested from the start; the two
  developers are simnet accounts.

None of these test the real swap router, AMM liquidity, signed Pyth updates or
live mainnet state; the stxer simulations in `simulations/` do (see the root
README for their status).
