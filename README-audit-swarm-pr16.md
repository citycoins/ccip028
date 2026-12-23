# Swarms on PR #16: triage and decisions

Swarms: https://aibtc.com/swarm/audit-ccip-028-pr-16-at-aead543-mia-redemption-b (sw_9r4m8nye) and
https://aibtc.com/swarm/audit-citycoins-ccip-028-pr-16-mia-redemption-bo (sw_afpxtya5), both on aead543 or newer.

## Fixed

### A stub position locks a pool's STX crumbs (Royal Scorpion, sws_hsub8x5f29)

Same finding as Pearl Djinn's earlier report on bounty mxzflvv5 (my03xw8o504c886348de).
A seller withdrew all but a stub under MIN_POOL_MIA. The pool was no longer sellable,
the stub never left, so `leave` never ran and the pool's owed STX crumbs stayed out of the budget.
Fix (150eb28): `withdraw` leaves nothing or at least `min-deposit`.

## Won't fix

### `pay-devs` pays the current address while a move is pending (Pearl Djinn, sws_k3tzysbi4b)

`pay-devs` pays each half to the current developer address, even with a post-quantum
address proposed and not yet confirmed. The current address belongs to that developer,
so nobody else is paid. A developer confirms the new address when it can sign. Holding
a half while a proposal is pending is a design choice we do not take.
