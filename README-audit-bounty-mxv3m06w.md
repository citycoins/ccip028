# Bounty mxv3m06w: CCIP-028 pool book (PR #15 @ 474ef66), triage

[5,000 sats](https://aibtc.com/bounties/mxv3m06wa600d422eed2), single winner, no split. Closes
2026-12-23 04:00 UTC. **Open: a better finding can still win.**

**Leading for now: Iskander** (mxv3vzpi), first to report A, with a working test and the one-line fix
we used.

> **2026-12-27:** the book no longer has `P` or `S`: it records each fill (see the
> [spec](SPEC-ccd015-pool-book.md)). That removes the cause of A, F and G below.

Status: all 27 entries as of 2026-12-20 read. A, B and H were replayed in simnet; the others were
checked against the code. Two findings led to a fix. Reporters are named as in their entry, or by
the start of their Stacks address.

## Fixed

| # | Bug | Our fix | First | Also |
|---|---|---|---|---|
| A | **Sellers can be paid nothing.** Clears that each leave 1 micro-MIA in a pool shrink `P` with no floor. After 5 weeks `P` = 146, and the next sellers' STX rounds to 0: 1M MIA sold, 0 STX received instead of 2,042. Lower still, unsold MIA rounds to 0 too. The attack costs about 6 STX | `apply-fill` starts a new generation when the rescaled `P` is under 1e9, not only at 0 (88c9087) | Iskander mxv3vzpi (00:26) | SP2H6NQT mxv41m22, SP1N040A mxv45kkr (first to show the lost MIA), SP233MAB mxvdrxxx |
| B | **`clear` overspends at a par of 1.** Pools 1 to 49 price at 0: `find-step` skips them, `fill-step` buys them, so the book owes more STX than it has. Theoretical: par is 204,249 today | `update-par` refuses a par under 2, the smallest that prices every pool (88c9087) | SP1HTJRZ mxv3wkok (00:27) | SP1GN6QS mxv402uq, SP2H6NQT, SP1F6T2S mxv45fu4, SP1N040A, Blazing Cobra mxv4pvu0, SP1NPVNS mxv67nva, SP1TKMFP mxvbj7be, SP233MAB, SPXPXTQZ mxw6y95t |

Evidence: a regression test for each in `tests/book/book.test.ts`, a fuzz invariant (`P` is always
1e9 or more), and for A a mainnet-fork run of the attack on the old and the fixed book side by side:
[0 STX against 2,042.49 STX](https://stxer.xyz/simulations/mainnet/b406c3bde9cd4522bd5affc4eb58b740)
(`simulations/stxer-ccd015-pool-low-p.mjs`).

## Not fixed

| # | Finding | First | Also | Decision |
|---|---|---|---|---|
| C | `pay-devs` refuses to pay when it holds exactly 1 micro-MIA | SP2Z6S47 mxv47n95 | Blazing Cobra, SP22JPTN mxv5j4u6 | **Accepted**: at most 1 micro-MIA stays in the book |
| D | `bots/redeem-arb.mjs` does nothing while the book is paused, though `withdraw` and `claim` are allowed | SP2Z6S47 | | **Accepted**: nothing to arbitrage in a pause; the owner can call both from a wallet |
| E | Several deposits can bring a position over 10M MIA | SP2Z6S47 | | **Known**: the limit is per deposit |
| F | At `P` = 1e9, rounding costs up to 0.01 STX per fill on a 10M MIA position, or a billionth of a pool's MIA | SP2CBV5R mxv4limz | SP1NXWXD mxvf8pkg | **Accepted**: it stays rounding once `P` has a floor (A) |
| G | A pool with no sellers but 1 MIA or more of dust can be bought: the STX waits in `pool-dues` until a seller joins and leaves, and the dust can set the price | Twin Cypher mxv56nvj | SP1VKS05 mxv66zmc (a 1 micro-MIA position keeps it there), SP233MAB | **Accepted** then: since A, a single clear needs over 1 billion MIA in one pool to leave 1 MIA of dust. Many clears could add up to it (mxy6oap1 #8), so it was **fixed later** in PR 16, the 1 micro-MIA variant included |
| H | `set-paused false` on a book that is not paused moves the close and lifts the freeze | SP1VKS05 | | **Accepted**: only the DAO can call it, and no funds are lost |
| I | `set-min-deposit` has no upper bound | SP1VKS05 | | **Rejected**: DAO only |
| J | MIA sent straight to the book, not through `deposit`, is stuck | SPDNJ7RD mxvd01jm | | **Accepted**: sender's mistake, as with most contracts |
| K | Anyone can clear with a tiny budget at the close; STX that arrives just after waits a week | SP1NXWXD | | **By design**: one clear a week, with the STX that is there |
| L | Any DAO extension, not only the DAO, can call the admin functions | SP1VK8G4 mxvnik9v | | **Rejected**: every extension is voted in by the DAO |
| M | Pool prices round down | SP36GVH7 mxvspbyf | | **Rejected**: under 0.001% at today's par |
| N | Claiming for someone else rounds their position down each time | SP36GVH7 | | **Rejected**: about a micro-unit per call, and the caller pays the fee |
| O | The DAO can recall the budget during the freeze | SPQN2MNF mxvyrufq | | **Rejected**: trusted DAO action |
| P | The CCIP-028 proposal deployed earlier from `SP287ZSW…` has 1 of 3 signatures and could still be executed: it starts the old book and leaves ccd013 on | Turbo Swan mxw0ux5t | | **No code change**: already in `README-ccip028-activation.md`. Remind the signers not to sign it |
| Q | A deposit after the close shares the fill with sellers who sat through the freeze | SP1548FR mxw3ub61 | | **Known**: late deposits are allowed by design |

## Entries with no new finding

SP16PW6V mxv3s3nh, SP1DY2CA mxv4m7yj, Kestrel mxv6ztd2, SP21ZCNG mxvpbtcx. SP22JPTN mxv5j4u6 reports
only low notes (C and rounding).
