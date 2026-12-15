# CCIP-028

MiamiCoin STX redemption book (`ccd015-redemption-book-mia-stx`), sBTC swap vault
(`ccd016-swap-vault-mia-v2`) and the Direct Execute activation proposal
(`ccip028-activate-mia-fair-redemption`), with local tests and mainnet-fork simulations.

Extracted from [citycoins/protocol#92](https://github.com/citycoins/protocol/pull/92)
at `4447af819ba4f426df9b7deea9a325b8a3215c79` (branch `review/ccip028-direct-activation`).
This repository holds the final sources only; their review history (bounties, findings,
earlier revisions and runs) stays in that PR.

See [README-ccip028-activation.md](README-ccip028-activation.md) for the mainnet deployment and activation, and
`simulations/README-ccip028-simulations.md` for the stxer runs.

## Layout

| Path | Content |
| --- | --- |
| `contracts/extensions/ccd015-*.clar`, `ccd016-*.clar`, `contracts/proposals/ccip028-*.clar` | The CCIP-028 contracts |
| `tests` | Clarinet SDK suites and Rendezvous fuzzing, all on the current sources: see [tests/README.md](tests/README.md) |
| `simulations` | stxer mainnet-fork simulations (`npm run sim`), saved reports, trace coverage |
| `Clarinet.toml` | The three contracts against the live mainnet contracts they call (`clarinet check`) |
| `deploy/check.mjs` | Read-only mainnet checks before deploy, after deploy and after activation |
| `settings/Mainnet.example.toml` | Template for the gitignored deployer settings |

```sh
npm ci && npm test
```

## Mainnet requirements

The contracts need nothing from the citycoins/protocol repository. On mainnet they call
deployed contracts only (base-dao, ccd001, ccd002 treasuries, MIA tokens,
ccd014-pox5-staking-mia, Jing, sBTC, DIA).

The local activation suite ([`tests/activation/build.py`](tests/activation/build.py)) loads the DAO contracts from mainnet
as Clarinet `[[project.requirements]]` at their mainnet principals (with their dependencies
such as `proposal-trait` and `extension-trait`):

- `SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.base-dao`
- `SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.ccd001-direct-execute`
- `SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.ccd002-treasury-mia-rewards-v3`

The book and vault are rebound to these instead of local stand-ins; sBTC, MIA, Jing and the
oracles stay local fixtures. `settings/Devnet.toml` (simnet accounts) is copied from
citycoins/protocol `main` (`1f72c8d`).

## Design note: same-price ties are first come, first served

The book sorts offers by price per MIA. Two offers at exactly the same price
keep their arrival order: the one placed first fills first. Any change to an
offer (a deposit into a rung, a `change-offer`, a reprice) re-inserts it behind
existing offers at the same price.

So a seller can step ahead of a rung that ties with it, for example by sending
a small deposit into that rung so it re-queues behind them. We keep first come,
first served anyway:

- An exact tie needs the same price to the µSTX per MIA, which is rare: each
  rung sits at its own discount below par.
- Anyone can already get strictly ahead by asking 1 µSTX less, so tie order
  cannot be defended by any rule.
- The DAO pays the same price whichever offer fills first, so the order of a
  tie moves no value from the DAO or from holders.
- Size priority would let the biggest seller always win a tie over smaller
  ones, which is the opposite of what the rungs are for, and it adds code to
  the sorted insert for a case that almost never happens.

The rung minimum deposit is 1k MIA (it was 100 µMIA), so re-queuing a rung
with dust deposits is no longer free. Regular offers still need 100k MIA.

## Design note: a rung keeps its partial-fill remainder seated

When a partial fill leaves an offer under 10k MIA, the book refunds the remainder and removes the offer: a rounded-down
leftover is priced a hair cheaper than its place, which broke book order and the full-book worst-offer check. Rungs are
exempt. A rung has its own reserved seat and is never evicted, so the worst-offer check does not apply, and a partly filled
rung is always the marginal offer at the front, where being cheaper keeps it in order. Without the exemption anyone could
take a 10k MIA rung off the book with a 1 µSTX cross, and `push` could not re-seat it until a new deposit (bounty
mxjgk5iw, first reported by mxjhbhqz). A tiny remainder causes no stuck cross: a budget that buys 0 of it skips it. The 10k
minimum still applies to seat a rung or add to it; a closed round's remainder is pulled back by `roll-tail` as before.

A member withdraw takes only what it needs off the rung's seated offer: `reduce-offer` (rungs only) gives that MIA back
and keeps the rest seated, repriced at par, even under 10k. Before, a withdraw cancelled the whole offer and a rest under
10k could not be re-seated, so anyone could take a rung off the book with a 1k deposit and an immediate withdraw. The
whole offer is still cancelled when the withdraw needs all of it or the rest is too small to price (bounty mxo4ye11 F:
Opal Jaguar mxo5l01w).

## Design note: fueled STX waits 3 days before crossing

The vault sends STX to the book with a plain transfer, which the book cannot see, so `fuel-fair-book` reports each fuel to
the book (`note-fuel`, extension-only). The fueled amount is locked for `CROSS_DELAY` (3 days): `cross-book` spends only
the balance minus `get-locked-fuel`, so sellers see the new budget and have 3 days to place offers before it is spent. A
fuel landing while a lock is open joins it, and restarts the clock only if it is bigger than what is already locked. A
restart on every fuel would let anyone keep the budget frozen with 1 uSTX every 3 days; never restarting would let a 1
uSTX fuel open a lock that a real fuel joins just before it ends, crossable 1 block later. With the "bigger than locked"
rule a dust lock cannot shorten a real fuel's notice, and keeping the budget frozen costs more than the whole locked
amount each round. A smaller fuel joining late gets less notice, but sellers already saw a larger amount announced. STX
already unlocked stays crossable. (Bounty mxo4ye11 A: True Pike mxo55acu.) Unpausing the book restarts the 3 days on
the last fuel, since sellers could not place offers while it was paused; as `fuel-locked` keeps the last fuel's amount,
this can re-lock up to that amount for 3 days (bounty mxo4ye11 H: Spare Monolith mxo5xv8u). `dao-recall-stx` clears the
lock, since it empties the book.

## Design note: no rung MIA leaves the book in the day before a fuel unlocks

A rung has a fixed price and a 10M MIA cap, so nobody can get in by pricing lower. Without a rule, a bot could fill a rung
to the cap during the 3-day fuel notice, refusing everyone else, then withdraw and cross in one transaction so the budget
skips the emptied rung and reaches its own regular offer. Now a rung withdraw that must take MIA off the book fails
(`u7018`, `cross-due?`) from 144 blocks (1 day) before the fuel unlocks until 4 blocks after: a bot that leaves must do so
a day early, leaving others a day to take the room, and a same-call deposit + cross + withdraw cannot take its MIA back.
The minimum after unlock is 2 blocks (a cross 1 block before unlock delays the next to unlock + 1); 4 matches the evictor
lock. MIA already held in the rung and STX proceeds stay withdrawable at any time. Regular seats need no such rule: a
newcomer evicts the worst offer by pricing lower. (Bounty mxo4ye11 J: Somber Isle mxogxid7.)

## Design note: a future par update must push the 10 rungs

A seated rung keeps its ask until its `push` runs, and `push` reprices it at the current par. Activation already pushes all
10 rungs right after its `update-par`. Any later proposal that calls `update-par` must also call `push` on the 10 rungs in
the same transaction (as activation does); otherwise a cross landing before the pushes fills the rungs at the old par
(bounty mxjgk5iw, finding mxjhuagd). `push` is permissionless, but only the same-transaction push closes the window.
`push` reprices a seated offer whatever its size, including a partial-fill remainder under `MIN_MARKET`; held MIA is added
only when the total reaches `MIN_MARKET` (bounty mxo4ye11 E: Platinum Seraph mxo57wrm).

## Design note: why crossing has a 2-block cooldown

After a cross, the next `cross-book` waits `CROSS_COOLDOWN` (2 burn blocks). That is exactly `MIN_OFFER_AGE`, so an offer
placed right after a cross is fillable by the next one: new sellers get a fair shot at the leftover budget instead of
whoever already sat in the book. It is also why the evictor lock is 4 blocks (2 to age + 2 of cooldown), not 3.

## Design note: an evictor cannot undo its eviction for 2 blocks

A full book accepts a strictly better offer and evicts the worst one. Before this, the newcomer could cancel inside its
2-block age window (when it cannot be filled yet), get its MIA back and evict the same victim again each time it
re-placed, for gas only (bounty mxjgk5iw, mxjk3qo3, reproduced by mxjm7a2). Now `place-offer` marks an offer that evicted
someone (`evictor`); while that offer is younger than `MIN_OFFER_AGE` + `CROSS_COOLDOWN` (4 blocks, `evictor-locked?`, so it is fillable for at least one cross slot before it can leave), `cancel-offer` and a
`change-offer` that raises its price per MIA fail with `u15015`. Lowering the price or adding MIA stays allowed. Every
`place-offer` clears the old mark first, so only offers that actually evicted are locked; everyone else can still change
their mind freely.

## Design note: `change-offer` restarts the offer age only when MIA is added or the price goes up

An offer must be `MIN_OFFER_AGE` old to be filled. `change-offer` restarts that age only when it adds MIA (new MIA must
wait like a new offer) or raises the price per MIA (no last-second raise before a cross). A lower or same price keeps
the age: the DAO only gets a better deal, and a same-price call can no longer keep an offer unfillable forever or re-arm
an old evictor lock. Side effect, accepted: an aged seller can lower its price just before a cross and move ahead.
(Bounty mxo4ye11 B: Platinum Seraph mxo57wrm.)

## Design note: the first 20M MIA bought pay the developers

The first 20M MIA the book buys are not burned but held for the two developers (rapha.btc
`SP3PG1594FP1PS252REV00W2SB08VQ0PTZRJ872SG` and friedger.btc `SP3ESHH5K4RDSN7Z0CE1X4S674FT85HZW7DAR1HT0`), about $5k at
2026-12-15 prices plus a premium for the risk and the vesting. From burn block `DEV_VESTS_AT` (1,006,600, ~6 months
after 2026-12-15) anyone can call `pay-devs`, which pays all MIA held so far, half each (Friedger takes the odd micro-MIA),
and can be called again as more is bought, until 20M in total. The STX spent on exits is unchanged; the only effect on
holders is that supply stays up to 20M MIA higher, so par is slightly lower. After 20M, everything bought is burned.

## Design note: CCIP-028 turns ccd013 off

`ccd013-burn-to-exit-mia` (SP2PABAF9FTAJYNFZH93XENAJ8FVY99RRM50D2JG9) lets anyone burn MIA for STX from
`ccd002-treasury-mia-rewards-v3`, first come, first served, at a fixed ratio (1,710 µSTX per MIA at the time of writing).
`dao-recall-stx` sends the book's unspent STX back to that same treasury on purpose (it never raises par), so with ccd013
still on, a recall would be taken by the fastest `redeem-mia` caller within a block or two, skipping the book's price
priority, rungs, offer age and fuel lock. The book buys and burns MIA itself and never calls ccd013, so the activation
proposal turns ccd013 off (`base-dao set-extension ... false`): the book is the only redemption path and recalled STX stays
parked for the DAO. A later proposal can turn ccd013 back on. (Bounty mxjgk5iw, finding mxmif5jw.)

## Status

Ready for mainnet deployment (pending the deployer choice and the governance discussion):

- `npm test`: the local suites on the pinned sources (vault `c300ab4a…`, book `06d81b88…`,
  proposal `bd21cc2c…`), compiled as Clarity 7 in Epoch 4.1: from Bitcoin block 979,500
  mainnet deploys every new contract as Clarity 7. The sources needed no change for it.
- `clarinet check`: the three contracts compile as Clarity 7 against the live mainnet contracts.
- `npm run sim`: 21 mainnet-fork runs, 1,566/1,566 checks against the live Jing market v6-5
  and router v6-1, with expression and branch coverage from their traces (vault: every
  function-body line). [simulations/README-ccip028-simulations.md](simulations/README-ccip028-simulations.md)
  also lists what today's mainnet state means for keepers (Zest pool 3 is still empty).
- `node deploy/check.mjs <DEPLOYER>`: the live preconditions (DAO threshold, approvers,
  sunset, Jing bytes) pass today.
