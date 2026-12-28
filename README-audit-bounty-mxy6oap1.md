# Bounty mxy6oap1: final audit of CCIP-028 (PR #14) — triage and decisions

Scope: `test/pr14-edge-sims` at bd92d95 (PR #14 = citycoins/ccip028 35b5d38, contracts unchanged).
21 submissions. Fixes ship in citycoins/ccip028#16 (on top of `feat/book-pools`).

## Fixed

### Ownerless MIA in a 0-seller pool sets the price — #8 Subtle Seren (mxy7b4v0), #21 mirror (mxz8c8vk)

Holds; reproduced with the reporter's Clarinet test. After two setup clears and 11 one-uSTX
clears on a 100M MIA position, rounding of P leaves about 1.09 MIA in pool 0 that nobody
owns. Once the only seller withdraws, the pool has 0 sellers but still more than
`MIN_POOL_MIA`, so the next clear buys it at par and lifts the uniform price for everyone
(a 51%-of-par seller was paid par: +10,008 STX). 2,233 uSTX also stayed owed to the empty
pool. It refutes mxv3m06w G's ">1B MIA" cost premise.

**Our fix vs the reporter's.** Subtle Seren proposed making `sellable` return 0 when a pool has
0 sellers. Any fix that waits for 0 sellers can be walked around: a last seller who keeps
1 micro-MIA (already noted under mxv3m06w G), or one who sold out and has not claimed, keeps the
count above 0 and the ownerless MIA still set the price (both reproduced on b466231 with the
production constants: 20,425 STX paid for 10M MIA asked at 51% of par, instead of 10,417).

(2026-12-27: `P` is gone. The book now records each fill, so a fill leaves less than 1 micro-MIA per
seller to nobody and there is nothing for the clear to take out; the rest of this section describes
the fix as it was in PR #16 until then.)

So the MIA no longer builds up in the first place. After each partial fill a pool keeps only what
its sellers can own, `ceil(q × P' / P)`, and the same clear burns the rest. When the last seller
leaves, the few micro-MIA of rounding still there move to `unowned-mia`, which the next clear burns,
the owed crumbs go back to the budget and the pool restarts on a new generation. The seller's
transaction moves exactly their own MIA, so exact post-conditions hold. Spec: "Ownerless MIA".
The reporter's test passes (`tests/book/sellerless-pool-dust.test.ts`), as do both variants
(`tests/book/ownerless-mia.test.ts`); fuzz invariant `unowned-mia-is-dust`.

### A clear on a starved budget delays the buyback a week (found during triage)

`clear` is open to anyone at the close and spends only what is in the book. While the vault's
STX waits (nobody called `fuel-fair-book`), anyone could clear first for a tx fee and push that
STX to the next epoch. A stxer fork on a5ac5ef showed the delay; on the fix, every clear first
pulls the vault's STX (`fuel-fair-book`, error ignored when empty), so the first clear spends it
(416/416 checks, scenarios A-D). A budget under 1 STX (`MIN_CLEAR_USTX`) now buys nothing: a
dust budget took MIA at a price that rounds to 0 uSTX. Deploy order becomes dev pay, vault,
book, proposal.

### Developers can move their payout address (requested, not a finding)

`propose-rapha`/`confirm-rapha`, `propose-friedger`/`confirm-friedger`: the current address
proposes, the new one confirms (contract-caller), e.g. to move to a post-quantum address.

## Holds, not fixed (decisions)

- **#14 F1 (mxyb6v2g), #13 (mxyb3mc6): Velar/Zest legs floored at 1%, not 0.6%.** Kept at 1% on
  purpose: a tighter floor risks not finding liquidity to swap. Sandwich room is at most ~40 bps
  of the Velar/Zest slice of a ≤1M-sat chunk.
- **#20 (mxyp8uhn), #18 (1) (mxyl8thp): Jing limit not grossed up for fee and rebate.**
  `jing-take` is DAO-only and has no output check (worst case ~1.3% under mid instead of 1%);
  the DAO's frontend adds a post-condition on the STX received. `router-swap` (anyone) already
  checks the total received against the floor. The split revert in #18 is safe (DAO can use
  jing = 0).
- **#6 (mxy77f5m), #7 (mxy77gbq, duplicate): a sats donation denies a small fund its maker
  window.** Not fixed: the sale still clears at or above the DAO floor (−1%), nothing is lost or
  stuck; it is the trade-off of the mw4761 H2 restart rule.

## Does not hold

- #1 F2 (mxy6ybcr) and #10 (mxy8883j): split allowance too small for a Zest refund. Zest only
  pulls the sBTC it fills (clmm-pool L458); only the Jing refund is re-pulled, covered by 2 × min-x.
- #7 F3: split floor underflow on Velar-only unsold; router `unsold` ≤ jing + zest + dlmm.

## Out of scope (hold, but not a paid category)

#1 F1 dev pay not checked at activation (deploy procedure), #3 gain-of truncation (mxv3m06w F,
rounding), #4 floor ratchet by donation and DIA staleness, #7 F2 sweep guard (DAO only),
#11 DIA timestamp alignment, #14 F2 recalled sBTC re-pulled (designed pipe), #15 and #16 DIA
emergency path (DAO only), #18 (2) Velar fallback venue (DAO picks), #19 Pyth fee float (0 at
activation).

Verification only, no finding: #2, #5, #9, #12, #17.

Payouts: not decided yet.
