# Spec: ccd015 pool book (prototype)

Status: prototype on branch `feat/book-pools`. Source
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
  | `deposit` | yes | yes (more MIA only helps the buyer) |
  | `move` to a cheaper pool (higher index) | yes | yes |
  | `move` to a more expensive pool | yes | no (`u15031`) |
  | `withdraw` | yes | no (`u15031`), except while paused |
  | `claim`, `claim-for`, `claim-many` | yes | yes |

  What is in the pools when the freeze starts is committed to the auction.
- **Pause** (DAO): blocks `deposit`, `move` and `clear`. `withdraw` and the claims stay open, even in
  the freeze. An unpause moves the close to at least `UNPAUSE_NOTICE = 288` blocks away (a day
  open plus the freeze).

### Clearing

`clear`: anyone, once the epoch has closed (`u15032` before), not while paused.

1. `budget = book STX balance − owed-ustx`. The STX fueled until the clear counts. No snapshot is
   needed: with one price, the budget only decides how deep the auction goes, not who comes first.
2. Walk the pools cheapest first (49 → 0), with `cum` = MIA taken so far:
   - if `(cum + q_t) × p_t ≤ budget × PAR_SCALE`: the pool fills completely, and it becomes the
     clearing pool;
   - otherwise, if `budget × PAR_SCALE / p_t > cum`: the pool fills partly, up to that amount, it
     becomes the clearing pool, and the walk stops;
   - otherwise the walk stops; the clearing pool stays the previous one.
   - Pools under 1 MIA (`MIN_POOL_MIA`) are skipped. Rounding can leave a few micro-MIA nobody
     owns in a pool; without this they could set the price for everyone.
   - No pool is ever priced at 0: `update-par` refuses a par under 2 (scaled), the smallest that
     gives all 50 pools a price.
3. Every pool cheaper than the clearing pool fills completely, and the clearing pool by its share.
   **Everyone is paid the clearing pool's price**: `floor(f_t × p_clear / PAR_SCALE)` per pool.
   The total is at most the budget.
4. The first 20M MIA bought go to the developer-pay contract (see below); the rest is burned. The
   STX is credited to the pools (`owed-ustx += spent`, and each pool's `owed`); sellers claim it.
5. The next epoch closes `EPOCH_LENGTH` after the clear. A clear that buys nothing still succeeds,
   so the freeze always ends. A seller who wants out after the close can call `clear` themselves.

With one price, posting your real minimum is the best strategy. A last-block deposit at a lower
price only lowers the price for sellers who would not have accepted it anyway. Splitting MIA
across addresses gains nothing.

### Developer pay

The first 20M MIA the book buys are not burned: `clear` sends them to a separate contract,
`ccd015-dev-pay-mia`, deployed from the same address. The book keeps no state for it: it counts
everything it ever bought (`total-bought-mia`), so what went to the developers is
`min(total-bought-mia, 20M)` and the rest was burned. `clear` prints `burned` and `to-dev` next to
`acquired`; `get-info` shows `total-to-dev-mia` and `total-burned-mia`. The STX paid to sellers
does not change.

`ccd015-dev-pay-mia` has no admin and no state. From burn block 1,006,600 (about mid-June 2027)
anyone can call its `pay-devs`, which pays its whole MIA balance, half to rapha.btc and half to
friedger.btc (`u15016` before that block, `u15017` with nothing to split). The addresses, the date
and the cap are constants.

### Pro-rata accounting per pool

Liquity's stability-pool scheme (product P, sum S), per pool:

- Pool state: `mia` (unsold), `P` (starts at `PRECISION = 1e18`), `gen`, `scale`, and for the
  rounding crumbs below `sellers` and `owed`.
- `sums[pool, gen, scale]` = S, the STX earned per unit of deposit, scaled by P.
- Position: `amount`, a snapshot `p0`, `s0`, `gen`, `scale`, taken at its last change.
- **Fill** `f` of `q` for `ustx`:
  - `S += ustx × P / q`.
  - If `f = q`: `gen += 1`, `P = PRECISION`, `scale = 0`, `mia = 0`.
  - Otherwise `factor = (q − f) × 1e18 / q`, `P' = P × factor / 1e18`. If `P' < SCALE_FACTOR
    (1e9)`: `P' = P × factor × 1e9 / 1e18` and `scale += 1`. If that is still under
    `SCALE_FACTOR`, the leftover (under 1e-9 of the pool) is untracked dust: a new generation
    starts and the dust stays in the pool, owned by nobody. So P is always at least 1e9; a smaller
    P would round the next sellers' STX down to nothing.
- **Unsold MIA** of a position:
  - 0 if its generation ended;
  - `amount × P / p0` with no scale change;
  - `/ 1e9` once more after one scale change;
  - 0 after two or more.
- **Earned STX**: `amount × (S[gen, scale] − s0 + S[gen, scale+1] / 1e9) / p0`.
- Every action pays the earned STX first, then rewrites the position with a fresh snapshot.
- Rounding: `factor`, S and the gains all round down. So positions never claim more MIA than the
  pool holds, nor more STX than `owed-ustx`. The fuzz invariants check both.

Rounding crumbs of STX: each pool counts its sellers and the STX credited to it and not claimed
yet (`sellers` and `owed` in the pool's entry, so a clear or a claim updates them with the pool
write it does anyway). Every seller is paid before leaving, so whatever a pool owes when its last
seller leaves is rounding: it goes back to the budget (`owed-ustx` and `total-spent-ustx` go down
by it).

Bounds (uint128):
- A deposit is at most 10M MIA (`MAX_PER_TRANSACTION`).
- `amount × P ≤ 1e13 × 1e18`.
- S per unit is at most `price × P0` (the unsold fraction telescopes).
- `budget × PAR_SCALE ≤ 1.8e15 × 1e8`.

### Interface

| Function | Who | Notes |
| --- | --- | --- |
| `deposit (pool, amount)` | seller | `amount` from `min-deposit` (DAO setting) up to 10M MIA; same pool as an unsold position (`u15033`) |
| `withdraw (amount)` | seller | not in the freeze unless paused |
| `move (pool)` | seller | whole unsold position; in the freeze only to a cheaper pool. The MIA goes to the seller and straight back, so a move needs the seller's MIA post-condition |
| `claim` | seller | pays earned STX |
| `claim-for (owner)` | anyone | pays `owner` its earned STX; the STX only goes to the owner (a claim bot after each clear) |
| `claim-many (owners)` | anyone | `claim-for` up to 50 owners; owners without a position are skipped; returns the total paid |
| `clear` | anyone | after the close |
| `update-par`, `set-min-deposit`, `set-paused`, `dao-recall-stx` | DAO | the recall sends `budget` only, never sellers' unclaimed STX, to the rewards treasury |
| `get-position`, `get-pool`, `get-pools`, `pool-price`, `preview-clear`, `get-budget`, `is-frozen`, `get-info` | read-only | `preview-clear` shows what `clear` would do now |
| `ccd015-dev-pay-mia`: `pay-devs` | anyone | from `DEV_VESTS_AT`: pays its MIA, half to each developer (`u15016` before, `u15017` with nothing to split) |
| `ccd015-dev-pay-mia`: `get-info` | read-only | `held` and `vests-at` |

Errors:
- `u15000` unauthorized, `u15001` bad amount, `u15002` no position, `u15005` below minimum,
  `u15007` paused, `u15010` no budget, `u15011` par not set, `u15012` par calculation.
- `u15030` bad pool, `u15031` frozen, `u15032` epoch open, `u15033` other pool, `u15034` same
  pool.

## Attack review

| Attack | Pool book |
| --- | --- |
| Take a seller's place and be filled at once | No eviction, no immediate fill. |
| Fill the book with MIA that never sells | No capacity: anyone can always deposit. |
| Fill pools, withdraw at the close | No withdrawal in the freeze. What is in the pools then is sold at the clearing price. |
| Bait: a cheap deposit that scares others off, moved up at the end | Moving to a more expensive pool is frozen; one price makes undercutting pointless anyway. |
| Last-block undercut | It only lowers the price below what the undercut sellers would accept; posting your minimum wins. |
| Time `clear` or `fuel` | The result depends only on the pools and the budget; extra STX only goes deeper. |
| Never call `clear` (withdrawals stay frozen) | Anyone, including the seller, can call it; it never fails after the close (except while paused, when withdrawals are open). |
| Drain sellers' STX through the DAO recall | The recall takes `balance − owed` only. |
| A contract the seller calls moves their position to a cheaper pool | The book knows the seller as `tx-sender` (MIA v2 `transfer` requires it), so such a contract can act for them, as it could call MIA `transfer`. `move` sends the position's MIA to the seller and back, so in deny mode the wallet aborts it unless the seller signed an MIA post-condition, the same protection as for the MIA itself. `deposit` already moves the seller's MIA; `withdraw` only pays the seller. |
| Rounding drain | Everything rounds down; fuzz invariants on MIA and STX coverage. |
| Dust and spam | No capacity to spam; the 10M MIA ceiling bounds the arithmetic. |

## Trade-offs

- Sellers are paid once a week (the epoch), and claim, or a claim bot claims for them
  (`bots/claim-bot.mjs` calls `claim-many` after each clear).
- Prices snap to 1% steps.
- Remainders after two or more scale changes (fills that leave under about 1e-9 of a pool) round
  to zero. Dust left in a new generation is owned by nobody; it is bought with the pool's next
  sell-out, once the pool holds 1 MIA or more.
- One position per owner: to sell at two prices, use two addresses.

## Verification on the branch

- `npm test`: 86/86. The book suite has 100% lines, branches and functions (coverage gate):
  epochs, freeze, pause, uniform clearing (full, partial, cap below `cum`, nothing), claims,
  recall, the rescale and dust path, the smallest par, and par guards.
- A regression test runs 51 sellers in the cheapest pool: a newcomer still joins, nobody can
  withdraw in the freeze, and everything clears.
- A regression test replays the low-P attack: five weeks of clears that each leave 1 micro-MIA in a
  pool, then a 1M MIA sale, paid in full (it was paid 0 before the fix).
- `npm run fuzz:book`: 8 invariants, 5 seeds × 1000 runs, 0 runtime errors:
  - MIA conserved;
  - STX conserved;
  - owed covered by the balance and by the positions;
  - positions within the pools;
  - burns match the token;
  - state well-formed, P never under 1e9;
  - the developers get at most 20M MIA, and what the book sent equals what the developer-pay
    contract holds plus what it paid out;
  - no STX stranded in a pool without sellers.
- `npm run check` and the root `clarinet check` pass.
- stxer mainnet forks (CCIP-028 executed by 3 real approvers; see
  [the sims README](simulations/README-ccip028-simulations.md)):
  - activation, a vault cycle on the live Jing stack, and the first weekly clear: 71/71;
  - a week with five sellers in five pools: uniform price, a pro-rata marginal pool, the freeze,
    a recall that leaves the sellers' STX, one `claim-many` for everyone, and a bait contract's `move` aborted by deny-mode post-conditions: 103/103;
  - the low-P attack on two books side by side: without the fix P falls to 146 and a seller of
    1M MIA is paid 0 STX; with it P stays above 1e9 and they are paid 2,042.49 STX: 106/106;
  - `bots/redeem-arb.mjs` and `bots/claim-bot.mjs` with their own plans and post-conditions: 40/40.
    With 3,000 STX in the book and a rival in pool 5, the arbitrage bot deposits into pool 6,
    one step cheaper, and takes the whole budget: undercutting by one pool paid it more than
    joining the rival nearer par;
  - book and proposal negatives: 51/51;
  - the costs below, with 50 fresh sellers holding real MIA, one in every pool: 239/239;
  - the DAO recall of the book's STX to the rewards treasury: 38/38.

## Costs

`clear` reads every pool once to find the clearing pool, then reads and writes each pool it fills
(the pool entry, which also carries its seller count and what it owes them, and its sum for the
current generation and scale). About 4 reads and 2 writes per filled pool, so the worst case is
all 50 pools filled. The walk reads par once, not once per pool. `claim-many` pays each seller
and lowers `owed-ustx` once for the whole batch, so a claim costs the seller's position, its pool,
two sums and the STX transfer. Keeping the developer pay in its own contract adds no state to the book: the
clear that crosses 20M MIA costs the same as any other (one MIA transfer more while under the
cap). The number of sellers does not matter, and the
partial-fill, rescale and dust branches cost the same as a sell-out.

Measured on a mainnet fork with real MIA
([stxer](https://stxer.xyz/simulations/mainnet/0af0775dc0587d34b2db092412dbe537),
`simulations/stxer-ccd015-pool-costs.mjs`), against the epoch 4.x tenure limits (runtime
5,000,000,000; 30,000 reads; 200 MB read; 15,000 writes; 15 MB written):

| Call | Reads | Writes | Read bytes | Write bytes | Runtime | Largest share |
| --- | --- | --- | --- | --- | --- | --- |
| `clear`, all 50 pools sell out | 277 | 107 | 64,915 | 12,341 | 872,269 | 0.92% (reads) |
| `clear`, 49 pools sell out, pool 0 partly | 277 | 107 | 64,897 | 12,341 | 873,957 | 0.92% (reads) |
| `clear`, all pools empty | 71 | 5 | 43,073 | 90 | 252,886 | 0.24% (reads) |
| `claim-many`, 50 sellers | 356 | 151 | 59,012 | 9,151 | 1,647,785 | 1.19% (reads) |
| `deposit`, new position | 16 | 4 | 45,761 | 313 | 67,461 | 0.05% (reads) |
| `move` (MIA out and back; one-week fork) | 26 | 7 | 56,652 | 469 | 98,305 | 0.09% (reads) |
| `claim-for`, one seller (activation fork) | 12 | 4 | 35,647 | 198 | 67,128 | 0.04% (reads) |

Before this branch's cost pass (the PR 15 merge) a full clear took 476 reads and 157 writes and
`claim-many` 703 reads and 249 writes. Moving the developer pay out and the seller count and
dues into the pool entry cut a clear to 326 reads; reading par once per walk, to 277. Lowering
`owed-ustx` once per `claim-many` instead of once per seller cut it from 454 reads and 200
writes to 356 and 151.

- Reads are the binding dimension; runtime stays near 0.03%. Against the older 15,000-read limit
  that the simulator still reports, a full clear is 1.8%.
- Default miners stop adding contract calls to a block at 25% of the remaining tenure budget, so
  a full clear and a full `claim-many` fit in any block that has room for a contract call.
- `tests/book/costs.test.ts` repeats the worst cases in simnet on every `npm test`, and fails above
  2% of any limit, above 300 reads or 120 writes for a full clear, and above 380 reads or 160
  writes for `claim-many`.

## Not done yet

- An independent review of the product/sum code, which is the riskiest part.
- Decide `EPOCH_LENGTH`, `FREEZE_LENGTH` and the step size (1%, 50 pools down to 51% of par).
