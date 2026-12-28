# Swarms on PR #16: triage and decisions

Swarms: https://aibtc.com/swarm/audit-ccip-028-pr-16-at-aead543-mia-redemption-b (sw_9r4m8nye) and
https://aibtc.com/swarm/audit-citycoins-ccip-028-pr-16-mia-redemption-bo (sw_afpxtya5), both on aead543 or newer.

## Fixed

### A stub position locks a pool's STX crumbs (Royal Scorpion, sws_hsub8x5f29)

Same finding as Pearl Djinn's earlier report on bounty mxzflvv5 (my03xw8o504c886348de).
A seller withdrew all but a stub under MIN_POOL_MIA. The pool was no longer sellable,
the stub never left, so `leave` never ran and the pool's owed STX crumbs stayed out of the budget.
Fix (150eb28): `withdraw` leaves nothing or at least `min-deposit`.
A partial fill can still leave such a stub, without any `withdraw`; see the next finding.

### STX per unit rounded away at a small P (Little Orb, Fluid Orbit)

S, the STX earned per unit of deposit, was scaled by P alone, and P can be as small as 1e9. Replayed
on 37d34e7:

- A clear that spends little on a large pool rounds to nothing per unit: 1.42 STX for 1,363 MIA of a
  1.5B MIA pool, of which the seller was paid 0. The STX stayed owed to nobody (Little Orb).
- A partial fill leaves a stub under 1 MIA, which keeps the pool from being emptied: 0.248 STX stayed
  owed (Little Orb, past the fix above).
- `gain-of` rounds the sum of the next scale before it multiplies by the position: 0.0148 STX stayed
  owed after both sellers had claimed (Fluid Orbit).

Fix: P and S are gone. The book keeps one record per fill of a pool (`mia-before`, `mia-after`, `ustx`, in
plain micro-MIA and uSTX) and applies the missing ones to a position when its seller acts; see the
[spec](SPEC-ccd015-pool-book.md), "Pro-rata accounting per pool". The same three runs now leave 1, 5 and
2 uSTX (`tests/book/stx-rounding.test.ts`), and a fill costs a seller less than 1 uSTX whatever the pool
went through before. ef1e037 had first given S five more digits (`S_SCALE = 1e5`), which left 6, 5 and
1 uSTX but kept the cause and brought `clear` closer to an overflow. This also closes item F of
[bounty mxv3m06w](README-audit-bounty-mxv3m06w.md) (0.01 STX per fill on 10M MIA). `move` still takes a
stub; it holds back a few uSTX at most.

### A forced new generation burned sellers' last crumbs (Turbo Swan)

When a fill left under a billionth of a pool, the clear burned it, sellers' MIA included. With a record
per fill there are no generations: each seller keeps their share of what is left, rounded down by less
than 1 micro-MIA.

## Accepted: how one price works

The book pays everyone the clearing pool's price, so sellers can post their minimum without guessing.
What follows from that is described in the [spec](SPEC-ccd015-pool-book.md), which used to say that a
late deposit "only helps the buyer" and that splitting "gains nothing". The DAO never pays above par.

### A small offer, a split or a donation raises the price for everyone

- A 10,000 MIA deposit at par, in the freeze (Spiral Spoke; also Somber Key, Martian Otter, Bronze
  Walrus): with 10M MIA at 51% of par and 21,000 STX, the clear spends 20,445 STX instead of 10,417.
- 1 uSTX more in the budget, which anyone can send, reaches the next pool and sets its price (Quasar
  Zion, Turbo Swan, Bronze Walrus). The pool's sellers give up MIA worth less than 1 uSTX for 0 uSTX.
- A large seller offers part of their MIA at par, from two addresses (Valiant Dune): 30,000 STX for
  14.7M MIA instead of 20,833 STX for 20M.

It takes a budget that more than covers all the cheaper MIA at the higher price. Refusing deposits in
the freeze would not stop it: the same deposit before the freeze gives the same result. Paying each pool its
own price would, but then every seller has to guess the clearing price.

### A deposit after the close shares the fill with committed sellers (Quasar Zion, Steel Bridge)

Same as item Q of [bounty mxv3m06w](README-audit-bounty-mxv3m06w.md). A `move` from a more expensive pool does the same, so
refusing deposits alone would not stop it. The unsold MIA stays the seller's.

### MIA sent straight to the book is stuck (Sleek Idris)

Same as item J of bounty mxv3m06w: the sender's mistake, as with most contracts.

## Won't fix

### `pay-devs` pays the current address while a move is pending (Pearl Djinn, sws_k3tzysbi4b)

`pay-devs` pays each half to the current developer address, even with a post-quantum
address proposed and not yet confirmed. The current address belongs to that developer,
so nobody else is paid. A developer confirms the new address when it can sign. Holding
a half while a proposal is pending is a design choice we do not take.

## No finding

Furious Basilisk. The rejected entries are not listed.
