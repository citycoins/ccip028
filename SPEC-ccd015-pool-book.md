# Spec: ccd015 pool book

Status: in `main`, not deployed; see "Settled before the launch". Source
`contracts/extensions/ccd015-redemption-book-mia-stx.clar` (3.0.0), pinned in
`tests/source-hashes.json`, with the vault (`ccd016-swap-vault-mia-v2`) and the CCIP-028
proposal that activates both.

## Why

A book with a fixed number of slots lets a seller hold a slot for free while its offer cannot be
bought: honest sellers are crowded out and the STX sits idle. Timing rules on top of the slots
(eviction windows, offer ages, closing times) only move the race. The pool book removes the
scarcity instead: any number of sellers share a price pool, and one weekly auction sells them at
one price.

## Goals

1. Price decides who sells; timing does not.
2. No seller can block another: no capacity limit, no eviction.
3. A deposit that can influence others' decisions is exposed to filling.
4. The DAO never pays above par; the mining treasury never changes; unspent STX goes back to the
   rewards treasury.
5. Every loop is bounded, so the work per call does not grow with the number of sellers.

## Design

### Pools

- `POOL_COUNT = 50` pools. Pool `t` asks `par × (10000 − 100·t) / 10000`: pool 0 is par, pool 49
  is 51% of par.
- Prices are relative to par, so an `update-par` reprices every pool. No pool can be above par.
- Any number of sellers share a pool. Each owner has one position, in one pool.

### Epochs

- The first `update-par` opens epoch 1, closing `EPOCH_LENGTH = 1008` burn blocks (about a week)
  later. Sellers get a full week before the first clear.
- **Freeze**: from `FREEZE_LENGTH = 144` blocks (about a day) before the close until `clear`:

  | Action | Open | Freeze |
  | --- | --- | --- |
  | `deposit` | yes | yes (also after the close, until `clear`) |
  | `move` to a cheaper pool (higher index) | yes | yes |
  | `move` to a more expensive pool | yes | no (`u15031`) |
  | `withdraw` | yes | no (`u15031`), except while paused |
  | `claim`, `claim-for`, `claim-many` | yes | yes |

  What is in the pools when the freeze starts is committed to the auction. Others can still
  deposit or move to a cheaper pool until `clear`, and share or take the budget.
- **Pause** (DAO): blocks `deposit`, `move` and `clear`. `withdraw` and the claims stay open, even in
  the freeze. An unpause moves the close to at least `UNPAUSE_NOTICE = 288` blocks away (a day
  open plus the freeze).

### Clearing

`clear`: anyone, once the epoch has closed (`u15032` before), not while paused.

0. The clear first pulls the vault's STX (`fuel-fair-book`; its error when the vault is empty is
   ignored). So nobody can close an epoch on a starved budget while the vault's STX waits, which
   would push the buyback back a week.
1. `budget = book STX balance − owed-ustx`. A budget under 1 STX (`MIN_CLEAR_USTX`) buys nothing: it
   would take MIA at a price that rounds to 0 uSTX. The STX fueled until the clear counts. No snapshot is
   needed: with one price, the budget only decides how deep the auction goes, not who comes first.
2. Walk the pools cheapest first (49 → 0), with `cum` = MIA taken so far:
   - if `(cum + q_t) × p_t ≤ budget × PAR_SCALE`: the pool fills completely, and it becomes the
     clearing pool;
   - otherwise, if `budget × PAR_SCALE / p_t > cum`: the pool fills partly, up to that amount, it
     becomes the clearing pool, and the walk stops;
   - otherwise the walk stops; the clearing pool stays the previous one.
   - Pools under 1 MIA (`MIN_POOL_MIA`) are skipped. Rounding can leave a few micro-MIA nobody
     owns in a pool; without this they could set the price for everyone. They cannot add up to
     1 MIA either: see "Ownerless MIA" below.
   - No pool is ever priced at 0: `update-par` refuses a par under 2 (scaled), the smallest that
     gives all 50 pools a price.
3. Every pool cheaper than the clearing pool fills completely, and the clearing pool by its share.
   **Everyone is paid the clearing pool's price**: `floor(f_t × p_clear / PAR_SCALE)` per pool.
   The total is at most the budget. Any fill, however small, makes a pool the clearing pool, so
   one more uSTX in the budget can raise the price for everyone.
4. The first 20M MIA bought go to the developer-pay contract (see below); the rest is burned, with
   the MIA that rounding left to nobody (see "Ownerless MIA"). The
   STX is credited to the pools (`owed-ustx += spent`, and each pool's `owed`); sellers claim it.
5. The next epoch closes `EPOCH_LENGTH` after the clear. A clear that buys nothing still succeeds,
   so the freeze always ends. A seller who wants out after the close can call `clear` themselves.

Posting your real minimum is safe: you are never paid less than your pool's price, and you sell
everything when the clearing price is higher. It is not always the best strategy. The clearing
pool may fill only partly, so one pool cheaper can sell more. A large seller can raise the price
by offering part of their MIA higher, from one address or several.

A small offer in a more expensive pool raises the price for everyone when the budget more than
covers all the cheaper MIA at that price. This is accepted: the DAO never pays above par. The
alternative, paying each pool its own price, would make every seller guess the clearing price.

### Developer pay

The first 20M MIA the book buys are not burned: `clear` sends them to a separate contract,
`ccd015-dev-pay-mia`, deployed from the same address. The book keeps no state for it: it counts
everything it ever bought (`total-bought-mia`), so what went to the developers is
`min(total-bought-mia, 20M)` and the rest was burned. `clear` prints `burned` and `to-dev` next to
`acquired`; `get-info` shows `total-to-dev-mia` and `total-burned-mia`. The STX paid to sellers
does not change.

`ccd015-dev-pay-mia` has no admin. From burn block 1,006,600 (about mid-June 2027)
anyone can call its `pay-devs`, which pays its whole MIA balance, half to rapha.btc and half to
friedger.btc (`u15016` before that block, `u15017` with nothing to split). The date
and the cap are constants. Each developer can move their own half to a new address: the current
address calls `propose-rapha` / `propose-friedger`, the new one `confirm-rapha` / `confirm-friedger`
(both checked as `contract-caller`). Proposing again replaces the proposal, proposing itself cancels
it, and neither developer can touch the other's half.

This is what the draft post-quantum SIP ([sips#287](https://github.com/stacksgov/sips/pull/287)) needs
from a contract: there a post-quantum account is a new address (`SQ…` for one person, `SR…` for a
multisig), every key change gives another one, and "a contract that hard-codes a principal may have no
way to transfer its privileges". The contract accepts both kinds and checks no address version, so
nothing has to change when the SIP activates. Until its hard fork such an address cannot send
transactions: it can be proposed now and confirm afterwards (it needs some STX for the fee). A
developer should move while their current key is still safe: whoever can sign with it can propose
another address.

### Pro-rata accounting per pool

Every fill of a pool is kept as one record, in plain micro-MIA and uSTX:

- Pool state: `mia` (unsold), `fills` (how many it had; it only grows), `sellers` and `owed`.
- `fills[pool, index]` = `mia-before`, `mia-after` (the pool's MIA before and after the fill) and
  `ustx` (the STX paid for the difference).
- Position: `amount` and `next-fill`, the first fill not applied to it yet. A new position starts at
  the pool's current count, so only later fills touch it.
- **Applying a fill** to a position, both rounded down:
  - STX earned: `+ amount × ustx / mia-before`;
  - MIA unsold: `amount × mia-after / mia-before`.
- Every action applies the missing fills first, pays the earned STX, then rewrites the position.

Why every seller can be paid: if the positions of a pool add up to at most `mia-before`, their
rounded-down shares add up to at most `ustx` and at most `mia-after`. Deposits and withdrawals change
the pool and the position by the same amount, so this holds from one fill to the next.

**Rounding** costs a seller less than 1 uSTX and 1 micro-MIA per fill, whatever happened in the pool
before they joined.

**Catching up**: one call applies up to 50 fills. A pool has at most one fill per epoch, so that is
about a year of weekly fills. `claim`, `claim-for` and `claim-many` pay what the first 50 earned, save
the progress and can be called again. `deposit`, `withdraw` and `move` change the position's MIA, so
they need it up to date and are refused before that (`u15037`). `get-position` shows `fills-left`: 0,
or how many fills stay after the next claim. A position that sold out within those 50 fills is done,
however many fills follow. One that sold out later, say at its 60th missed fill, needs one more claim
before its seller can deposit again, although no MIA is left: after 50 fills some of it still was.

Until 2026-12-27 the book used Liquity's stability-pool scheme: a running product P of the unsold share
and a running sum S of STX per unit, both scaled. P shrank with every partial fill, so a pool that
had almost sold out left few digits for the sellers who joined next. That paid sellers too little
three times (bounty mxv3m06w A, bounty mxy6oap1 #8, swarm sw_afpxtya5). More digits only moved the limit
and brought `clear` closer to an overflow; a record per fill has no scale to run out of.

Rounding crumbs of STX: each pool counts its sellers and the STX credited to it and not claimed
yet (`sellers` and `owed` in the pool's entry, so a clear or a claim updates them with the pool
write it does anyway). Every seller is paid before leaving, so whatever a pool owes when its last
seller leaves is rounding: it goes back to the budget (`owed-ustx` and `total-spent-ustx` go down
by it). A seller who keeps a tiny leftover, for example after a partial fill, keeps the pool from
being emptied and its crumbs from going back: less than 1 uSTX per seller and fill.

### Ownerless MIA

Each position is rounded down on its own (three sellers of 10 MIA after a buy of 10 own 6.666666
each, 19.999998 of the 20 left). The pool cannot know that sum without visiting every seller, so the
crumbs stay in it: less than 1 micro-MIA per seller and fill. Rounding the pool down instead would leave
it short, and the last seller's withdrawal would fail.

- **A clear skips pools under 1 MIA**, so crumbs alone never set the price for everyone. To reach 1 MIA
  takes a million sellers' fills in one pool that never runs out of sellers (10,000 sellers over 100
  fills). Nobody gains by it: offering 1 MIA in that pool has the same effect.
- **When the last seller leaves**, the crumbs move to `unowned-mia` and the next clear burns them; the
  pool is then empty. The seller's own transaction moves exactly their MIA, so an exact post-condition
  on the book's MIA holds.
- **When a clear buys a whole pool**, its crumbs count as bought.

Burned leftovers are counted in `total-unowned-burned`, apart from `total-burned-mia`, and never go to
the developers; `clear` prints them as `unowned-burned`. The book's MIA is always the sum of its pools
plus `unowned-mia` (fuzz invariant).

This does not stop a seller from *offering* a little MIA at par: with one price for everyone and
enough budget to reach pool 0, any real offer there sets the price. That is the auction, not rounding.

Bounds (uint128, 3.4e38):
- `amount × ustx` and `amount × mia-after` are at most all MIA times all STX or all MIA: under 1e32.
- `budget × PAR_SCALE ≤ 1.8e15 × 1e8`.
- A deposit is at most 10M MIA (`MAX_PER_TRANSACTION`); the bounds above do not depend on it.

### Interface

| Function | Who | Notes |
| --- | --- | --- |
| `deposit (pool, amount)` | seller | up to 10M MIA; the position must reach `min-deposit` (DAO setting, `u15005`), so a top-up can be smaller; same pool as an unsold position (`u15033`) |
| `withdraw (amount)` | seller | not in the freeze unless paused; leaves nothing or at least `min-deposit` (`u15005`) |
| `move (pool)` | seller | whole unsold position; in the freeze only to a cheaper pool. The MIA goes to the seller and straight back, so a move needs the seller's MIA post-condition |
| `claim` | seller | pays earned STX, for up to 50 fills per call |
| `claim-for (owner)` | anyone | pays `owner` its earned STX; the STX only goes to the owner (a claim bot after each clear) |
| `claim-many (owners)` | anyone | `claim-for` up to 50 owners; owners without a position are skipped; returns the total paid |
| `clear` | anyone | after the close |
| `update-par`, `set-min-deposit`, `set-paused`, `dao-recall-stx` | DAO | the recall sends `budget` only, never sellers' unclaimed STX, to the rewards treasury |
| `get-position`, `get-pool`, `get-pools`, `pool-price`, `preview-clear`, `get-budget`, `is-frozen`, `get-info` | read-only | `preview-clear` shows what `clear` would do now, with the vault's STX counted in; `get-budget` and `budget-ustx` are the book's own STX |
| `ccd015-dev-pay-mia`: `pay-devs` | anyone | from `DEV_VESTS_AT`: pays its MIA, half to each developer (`u15016` before, `u15017` with nothing to split) |
| `ccd015-dev-pay-mia`: `propose-rapha`, `propose-friedger` `(next)` | that developer's current address | proposes a new address for their half (`u15035` for anyone else) |
| `ccd015-dev-pay-mia`: `confirm-rapha`, `confirm-friedger` | the proposed address | takes over that half (`u15036` for anyone else) |
| `ccd015-dev-pay-mia`: `get-info` | read-only | `held`, `vests-at`, the current and proposed addresses |

Errors:
- `u15000` unauthorized, `u15001` bad amount, `u15002` no position, `u15005` below minimum,
  `u15007` paused, `u15010` no budget, `u15011` par not set, `u15012` par calculation.
- `u15030` bad pool, `u15031` frozen, `u15032` epoch open, `u15033` other pool, `u15034` same
  pool, `u15037` more than 50 fills behind (claim first).

## Attack review

| Attack | Pool book |
| --- | --- |
| Take a seller's place and be filled at once | No eviction, no immediate fill. |
| Fill the book with MIA that never sells | No capacity: anyone can always deposit. |
| Fill pools, withdraw at the close | No withdrawal in the freeze. What is in the pools then is sold at the clearing price. |
| Bait: a cheap deposit that scares others off, moved up at the end | Moving to a more expensive pool is frozen. |
| Last-block undercut or deposit | Possible, by a deposit or a move to a cheaper pool. Sellers already in may sell less or nothing that week and cannot withdraw until `clear`. Unsold MIA stays theirs. |
| Raise the price with a small par offer, a split or a donation | Accepted, see Clearing. The DAO never pays above par. Blocking late deposits would not stop it: the same offer works before the freeze. |
| Time `clear` or `fuel` | The result depends only on the pools and the budget; extra STX goes deeper and can raise the price for everyone, up to par. |
| Never call `clear` (withdrawals stay frozen) | Anyone, including the seller, can call it; it never fails after the close (except while paused, when withdrawals are open). |
| Drain sellers' STX through the DAO recall | The recall takes `balance − owed` only. |
| A contract the seller calls moves their position to a cheaper pool | The book knows the seller as `tx-sender` (MIA v2 `transfer` requires it), so such a contract can act for them, as it could call MIA `transfer`. `move` sends the position's MIA to the seller and back, so in deny mode the wallet aborts it unless the seller signed an MIA post-condition, the same protection as for the MIA itself. `deposit` already moves the seller's MIA; `withdraw` only pays the seller. |
| Rounding drain | Everything rounds down; fuzz invariants on MIA and STX coverage. |
| Leave a pool almost empty so the next sellers are paid too little | A fill is recorded with its own numbers, so nothing carries over to sellers who join later. |
| Make a seller miss many fills | At most one fill per pool and epoch, however many people clear or deposit. After more than 50 the seller, or anyone for them, claims first. |
| Dust and spam | No capacity to spam; every product is far inside uint128. |

## Trade-offs

- Sellers are paid once a week (the epoch), and claim, or a claim bot claims for them
  (`bots/claim-bot.mjs` calls `claim-many` after each clear).
- Prices snap to 1% steps.
- A claim reads one record per fill the seller missed. A seller who missed more than 50 (about a
  year of weekly fills in their pool) needs more than one `claim` before they can deposit,
  withdraw or move; anyone can send those claims.
- The fill records stay on chain: at most one per pool and epoch.
- One position per owner: to sell at two prices, use two addresses.

## Verification on the branch

- `npm test`: 153/153. The book suite has 100% lines, branches and functions (coverage gate):
  epochs, freeze, pause, uniform clearing (full, partial, cap below `cum`, nothing), claims,
  recall, fills that leave 1 micro-MIA, more than 50 fills to catch up, the smallest par, and par
  guards.
- A regression test runs 51 sellers in the cheapest pool: a newcomer still joins, nobody can
  withdraw in the freeze, and everything clears.
- A regression test replays the low-P attack: five weeks of clears that each leave 1 micro-MIA in a
  pool, then a 1M MIA sale, paid in full (it was paid 0 before the fix).
- The fill records (`tests/book/fill-records.test.ts`): a seller who missed 55 fills is paid exactly
  what a weekly claimer gets; a sold-out seller who joins the same pool again is not touched by the
  fills in between; and three random runs of 25 weeks against exact shares (nobody overpaid, nobody
  short by more than the rounding below).
- A differential test (`tests/book/differential.test.ts`): 160 weeks of random calls against a second
  implementation that keeps no records and applies every fill to every seller at once. Results,
  refusals, payments and totals are the same to the micro-unit (18 seeds; 3 in `npm test`).
- A second, independently written suite (`tests/book/fill-records-adversarial.test.ts`) replays the raw
  fill records after every call: 49 to 101 missed fills, par, pause and minimum changes while far
  behind, contracts as sellers, recalls before late claims, pools at 1 MIA, 8B MIA in one pool against
  clears of 270M STX, and random runs.
- The STX rounding cases of swarm sw_afpxtya5 (`tests/book/stx-rounding.test.ts`): a small clear on a
  1.5B MIA pool that had almost sold out, a leftover under 1 MIA, fills that each leave little, and a
  495M STX clear that must not overflow.
- Six bugs planted in the accounting (rounding up the STX or the MIA, a new position that starts at
  fill 0, a fill count that restarts, no catch-up check, a sold-out position that waits for later
  fills) each fail at least one test.
- `npm run fuzz:book`: 10 invariants, 5 seeds × 1000 runs, 0 runtime errors:
  - MIA conserved;
  - STX conserved;
  - owed covered by the balance and by the positions;
  - positions within the pools;
  - burns (bought MIA and ownerless MIA) match the token;
  - state well-formed: a pool has exactly the fill records it counts, no position is ahead of them;
  - the developers get at most 20M MIA, and what the book sent equals what the developer-pay
    contract holds plus what it paid out;
  - no STX or MIA stranded in a pool without sellers;
  - MIA in the pools that no seller owns stays under 1 MIA;
  - sellers are not paid too little: what the book owes, and the MIA its pools hold, exceed what the
    positions add up to by rounding only.
- 4 properties, 5 seeds × 1000 runs, 0 runtime errors:
  - a clear does what `preview-clear` showed: one price, cheapest pools first, never over budget, and
    it buys all the budget reaches;
  - more STX never buys less MIA and never lowers the price;
  - a seller's deposit, withdrawal, move or claim changes nobody else's position;
  - a claim pays exactly what `get-position` showed, a second one nothing.
- `npm run fuzz:dev-pay`: 1 invariant and 3 properties, 5 seeds × 1000 runs each: `pay-devs` pays out
  everything, half each, and neither developer can touch the other's half.
- Ten more planted bugs (a price per pool, a fill recorded 1% short, no partial fills, a preview that
  ignores the vault, a clearing pool that never steps back, a claim that empties the fill record or
  pays 1% less, and three in the developer pay) each fail the fuzzing.
- The same on a build that applies 3 fills per call instead of 50 (`book-short`), 5 seeds × 1000 runs:
  sellers are over the limit all the time there, and never in the normal build. All six planted bugs
  fail this run.
- `npm run check` and the root `clarinet check` pass.
- stxer mainnet forks (CCIP-028 executed by 3 real approvers; see
  [the sims README](simulations/README-ccip028-simulations.md)):
  - activation, a vault cycle on the live Jing stack, and the first weekly clear: 80/80 (2026-12-31);
  - a week with five sellers in five pools: uniform price, a pro-rata marginal pool, the freeze,
    a recall that leaves the sellers' STX, one `claim-many` for everyone, and a bait contract's `move` aborted by deny-mode post-conditions: 110/110;
  - the low-P attack on the old product/sum book (474ef66) and this one side by side: there P falls to
    146 and a seller of 1M MIA is paid 0 STX; here they are paid 2,042.489999 of 2,042.49 STX: 106/106;
  - `bots/redeem-arb.mjs` and `bots/claim-bot.mjs` with their own plans and post-conditions: 40/40.
    With 3,000 STX in the book and a rival in pool 5, the arbitrage bot deposits into pool 6,
    one step cheaper, and takes the whole budget: undercutting by one pool paid it more than
    joining the rival nearer par;
  - book and proposal negatives: 51/51;
  - the costs below, with 50 fresh sellers holding real MIA, one in every pool: 239/239;
  - the DAO recall of the book's STX to the rewards treasury: 38/38.

## Costs

`clear` reads every pool once, for the clearing pool and for the fills, then writes each pool it
fills (the pool entry, which also carries its seller count and what it owes them) and one fill
record. A write counts as a read too, so that is about 3 reads and 2 writes per filled pool, and
the worst case is all 50 pools filled. The walk reads par once, not once per pool. `claim-many` pays each seller
and lowers `owed-ustx` once for the whole batch, so a claim costs the seller's position, its pool,
one record per fill they missed and the STX transfer. Keeping the developer pay in its own contract adds no state to the book: the
clear that crosses 20M MIA costs the same as any other (one MIA transfer more while under the
cap). The number of sellers does not matter, and a partial fill costs the same as a sell-out.

Measured on a mainnet fork with real MIA
([stxer](https://stxer.xyz/simulations/mainnet/4c6f2d74ee937088b772e28b199c2688), 2026-12-29,
`simulations/stxer-ccd015-pool-costs.mjs`), against the epoch 4.x tenure limits (runtime
5,000,000,000; 30,000 reads; 200 MB read; 15,000 writes; 15 MB written):

| Call | Reads | Writes | Read bytes | Write bytes | Runtime | Largest share |
| --- | --- | --- | --- | --- | --- | --- |
| `clear`, all 50 pools sell out | 180 | 107 | 87,027 | 12,541 | 1,006,129 | 0.71% (writes) |
| `clear`, 49 pools sell out, pool 0 partly | 180 | 107 | 87,027 | 12,541 | 1,006,921 | 0.71% (writes) |
| `clear`, all pools empty | 75 | 5 | 76,571 | 90 | 411,963 | 0.25% (reads) |
| `claim-many`, 50 sellers, one fill each | 305 | 151 | 53,041 | 7,096 | 6,894,703 | 1.02% (reads) |
| `claim-many`, 50 sellers, 50 fills each (simnet) | 2,755 | 151 | 385,665 | 11,908 | 13,261,667 | 9.18% (reads) |
| `deposit`, new position | 15 | 4 | 45,958 | 218 | 66,125 | 0.05% (reads) |
| `move` (MIA out and back; one-week fork, 2026-12-27) | 23 | 7 | 60,346 | 334 | 202,832 | 0.08% (reads) |
| `claim-for`, one seller (activation fork) | 11 | 4 | 35,793 | 158 | 172,388 | 0.04% (reads) |

Before this branch's cost pass (the PR 15 merge) a full clear took 476 reads and 157 writes and
`claim-many` 703 reads and 249 writes. The product/sum book that followed took 283 reads for a full
clear and 356 for `claim-many`; the fill records save one read per pool filled and one per claim.
In return a claim always walks its 50 steps, also for one fill: `claim-many` went from 1.7M to 6.9M
runtime, 0.14% of the limit. A seller who claims late costs one read per fill missed.

`clear` used to read each pool twice, and `fuel-fair-book` used to call the market to see whether the
vault is empty even when no batch was open. In simnet, before and after that change:

| Call | Reads | Writes | Read bytes | Runtime | Largest share |
| --- | --- | --- | --- | --- | --- |
| `clear`, all 50 pools sell out | 241 → 188 | 110 | 82,839 → 78,015 | 798,171 → 1,001,126 | 0.80% (reads) → 0.73% (writes) |
| `clear`, 26 pools, STX from the vault, no batch open | 191 → 142 | 64 → 63 | 571,327 → 78,018 | 1,097,872 → 795,619 | 0.64% → 0.47% (reads) |
| `fuel-fair-book`, no batch open | 27 → 7 | 2 → 1 | 525,296 → 34,165 | 540,848 → 45,666 | 0.26% (read bytes) → 0.02% (reads) |

- Reads and writes are the binding dimensions; runtime stays under 0.3%. Against the older 15,000-read limit
  that the simulator still reports, a full clear is 1.2%.
- Default miners stop adding contract calls to a block at 25% of the remaining tenure budget, so
  a full clear and a `claim-many` after one fill fit in any block that has room for a contract call.
  The worst `claim-many` (9.18%) needs about 37% of the tenure budget left; smaller batches need less.
- `tests/book/costs.test.ts` repeats the worst cases in simnet on every `npm test`, and fails above
  2% of any limit, above 200 reads or 120 writes for a full clear, and above 315 reads or 160
  writes for `claim-many`; `claim-many` for sellers 50 fills behind may use 10%.

## Settled before the launch

Rapha has reviewed the fill records, which replaced the product/sum code.

`EPOCH_LENGTH` (1,008 blocks), `FREEZE_LENGTH` (144 blocks) and the step size (1%, 50 pools down to 51% of par) are
final since 2026-12-30.
