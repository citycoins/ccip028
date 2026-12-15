# Bounty mxjgk5iwd1b2c82bb79c: triage

Audit of the MIA rungs + ccd015 (CCIP-028) after fixes. Reward 5,000 sats, closes 2026-12-15 04:00 UTC.
https://aibtc.com/bounties/mxjgk5iwd1b2c82bb79c

Triaged against PR #11 head **3d5dd24** (feat/mia-rungs). 32 submissions (31 at review start, 1 late on 2026-12-15 against d64b61f).

## Decision table

| # | Finding | First valid report | Severity | Decision |
|---|---|---|---|---|
| 1 | `dao-recall-stx` refills rewards-v3, which ccd013 (still enabled) pays first come, first served | mxmif5jwcb052f5f265d (stxer fork 48/48) | Low-Medium | **Fixed**: activation proposal turns ccd013 off (df94c40) |
| 2 | 1 uSTX cross dust-refunds a 10k MIA rung off the book; `push` cannot re-seat it | mxjhbhqzc3a4cefb88a8 #2 (best proof mxjpalmn4bc7690dd27a, stxer 41/41) | Low | **Fixed**: rungs skip the dust refund, remainder stays seated (12f8b01) |
| 3 | A seated rung keeps its old ask after `update-par` until pushed | mxjhuagd9d8bcd66ff26 (stxer 74/74) | Low | **Documented**: a future par update must push the 10 rungs in the same tx; not live today (d64b61f) |
| 4 | Flash eviction: evict the worst offer, cancel inside the age window, repeat | mxjk3qo30a9800a790ec (executed PoC mxjm7a2778078c30b00e) | Low | **Fixed**: evictor cannot cancel or raise its price for 2 blocks (3167036) |
| 5 | Book fuzz invariant expects the mining treasury | mxkpr9z3e97c73a5c59e | QA | **Fixed**: test only (8aed080) |
| - | `carried()` zeroes a position 4+ rescales behind | mxjhaxpr8005f068c6f4 (residual); bound by mxlxx15a5ace805fffaf | Info (max 0.01 MIA) | Not paid; HIGH claims (mxlcdmqj, mxn949, mxn937) rejected |
| - | `push` re-queues a rung behind same-price ties | mxjhbhqzc3a4cefb88a8 #1 | - | Excluded: ties are first come, first served |
| - | Bait contract drives tx-sender-keyed calls | mxjimgoidd6ee7686c9d | - | Excluded: proxy the victim signed |
| - | Dispatch strands funds | mxjzlfbr0815e4340a85 | - | False: no `as-contract?`, tx-sender stays the user |
| - | MIA sent straight to a populated rung goes to the last member out | mxo1f0af760f162852d9 (late) | Info | By design: README "gifts go to whoever is last out"; a gift, nobody's deposit is lost |
| - | Unrelated / placeholder | mxk1z7t1e9ca6388e6bb, mxksyma0ed1d74a44f48, mxn937n77ea11ec086ec | - | Not a finding |

Also changed outside the findings (Friedger): STX fueled by the vault waits 3 days before it can be crossed (`note-fuel`, `get-locked-fuel`).

## Winner: PAID

**mxjk3qo30a9800a790ec, Wide Sky** (SP1VKS050212SXEFR22DX8MYF4NFV8BB19S16JXRM), flash eviction: first report, exact trace,
and the fix we built on (lock the evictor during the age window; we marked only evictors and made it 4 blocks).
Accepted 2026-12-15 02:58 UTC; 5,000 sats paid in tx
0x188a11bdf141ffd9ad2f8fc5b45d2e0b9d95c98c110bfdbf65ed5f109fe0e5a9 (memo BNTY:mxjgk5iwd1b2c82bb79c); bounty status `paid`.

## Not paid: does not hold, out of scope, or info only

### Not a finding

| Submission | Claim | Why it does not hold |
|---|---|---|
| mxk1z7t1e9ca6388e6bb | "Audit report for CCIP-028": a BIP-322 sign/verify library | Unrelated to the contracts. |
| mxksyma0ed1d74a44f48 | P2MR (BIP-360) witness size maths | Unrelated to the contracts. |
| mxn937n77ea11ec086ec | `carried()` HIGH (link is `dpaste.com/PLACEHOLDER`) | No report behind the link; text is identical to mxn949us67576369da8e, posted 50 s apart from another address. Severity wrong anyway (see below). |
| mxjzlfbr0815e4340a85 | dispatch never moves the caller's MIA, so funds are stranded in the dispatcher | False. `mia-rung-dispatch` calls the rungs with plain `contract-call?` (L112, L127, L151) and no `as-contract?`, so `tx-sender` inside the rung is still the user: shares, MIA pulls and payouts all go to the user. |

### Excluded by the bounty's "Not paid" list

| Submission | Claim | Why excluded |
|---|---|---|
| mxjhbhqzc3a4cefb88a8 #1, mxjmaf4n27e291c51fc2 F1 | permissionless `push()` re-queues a rung behind same-price offers for free | Same-price ties are first come, first served by design (README "Design note"). `change-offer` always re-inserts behind ties; whether it is triggered by a deposit or by `push` changes nothing for the DAO. Doc nit: the README line "re-queuing a rung with dust deposits is no longer free" is true for deposits but `push` re-queues for gas only; reword. |
| mxjimgoidd6ee7686c9d, mxjm7a2778078c30b00e F-2 | tx-sender-keyed calls can be driven by a bait contract (forced 1 uSTX sale) | Needs the victim to call a malicious contract: the excluded "repricing someone's offer through a proxy they signed" case. Any contract a user calls can already move that user's MIA directly; post-conditions are the wallet-side defence, not a ccd015 bug. |

### `carried()` returns 0 after 4 rescales: Info, not HIGH

Claimed HIGH by mxlcdmqje433bfb63b1c, mxn949us67576369da8e, mxn937n77ea11ec086ec; MEDIUM by mxjw8ale632f24b72f46 F1.

What happens: a member's shares are worth `shares x unfilled-index / SCALE`. Each rescale fires only when the unfilled index falls below `MINT_FLOOR` (1e9, i.e. 99.9% of what was left got sold), then multiplies the index by 1000 and divides shares by 1000. `carried()` (mia-rung L201-209) gives up after `MAX_SCALE_STEPS` = 3 and returns 0 for a position 4+ rescales behind; `earned()` folds only steps 0..3.

Why it is tiny: four rescales mean the member's unsold MIA shrank by at least 1000x four times. Since the index never exceeds `SCALE` (1e12), what is left of even a full 10M MIA position is at most about 10,000 uMIA = **0.01 MIA**, plus the STX that 0.01 MIA would fetch. mxlxx15a5ace805fffaf showed this bound and the repo's own `tests/rungs/mia-rung-rescale4.test.ts` matches it.

Can it be looped? No. It needs four rescales in one epoch, i.e. 99.9% of the rung sold four times over through real crosses at the rung's price, which the DAO budget pays for. It costs each dormant member at most 0.01 MIA once per epoch, and the dust stays in the rung for the last member out. No one can farm it for profit.

Status: Info (dust above the 1 uMIA exclusion but economically nothing). Optional fix: in `sync`, roll the epoch instead of a 4th rescale.

### Info only (true but no loss, privileged, or by design)

| Submission | Note |
|---|---|
| mxjgx1dv04c1226f2f10 | roll-tail can close an epoch (reserve claim) where a fresh epoch would rescale. No loss: reserve claims add up exactly. |
| mxjj3ga3afc26b016290 F1, mxmhp1uz817136b18139 (1), mxjskoto0e9955a8b167 F2 | DAO / an enabled extension calling `update-par` before activation makes `execute` revert. Privileged actor only. |
| mxjj3ga3afc26b016290 F3 | MIA sent straight to the book is locked. Same stance as donations: no sweep. |
| mxjj3ga3afc26b016290 F2 | a 1 uMIA partial withdraw at exactly 10,000 MIA drops the rung under MIN_MARKET. Member's own action; re-deposit fixes it. |
| mxjo7wdzc8e15c2b58a5 F1 | committed par never expires; new offers fill at the stale snapshot. By design: par is the DAO's snapshot and refresh duty. |
| mxjo7wdzc8e15c2b58a5 F2, mxjmaf4n27e291c51fc2 F3 | `deposit`/`push` swallow book errors / return `ok false` after a reprice. Observability only; MIA stays in `held-mia`. |
| mxjo7wdzc8e15c2b58a5 F3, mxjw8ale632f24b72f46 F3 | `get-position` reads 0 after a dust-refund cross until `sync`. Read-only display. |
| mxjw8ale632f24b72f46 F2 | a kept partial-fill remainder is not re-sorted. Its per-MIA price only drops and it is already at the front. |
| mxjw8ale632f24b72f46 F4 | `get-state().ask` differs from the seated ask after `update-par`. Display of finding "stale seated rung" (see hold list). |
| mxjw8ale632f24b72f46 F5 | per-segment floor rounding, overflow pre-checks. Under 1 uSTX / unreachable. |
| mxmhp1uz817136b18139 (2) | gifted MIA is shared by everyone in the pool, not "last out". README wording; no value lost. |
| mxnbduln6d6c9c4014d0 | after `dao-recall-stx` the book still accepts offers it cannot fill. DAO-triggered; `cancel-offer` returns MIA. |
| mxji3sxk102d86d83e96 residual, mxjskoto0e9955a8b167 F1 (cooldown part) | a dust cross refreshes the 2-block cooldown. `cross-book` spends the whole book balance, so a "dust" cross is a real fill; only possible when the book is empty. |
| mikeytenji mxjk3qo30a9800a790ec F2 | dispatch is all-or-nothing; one bad rung rolls back the batch. Caller's choice of rungs. |
| mxjhm4yw57acb1d8ac77 | `deploy/check.mjs` expects paused book and 10k min-deposit vs 100k in book/proposal; stale README hashes. Deploy tooling, fix before deploy. |

### Reviews with no new finding (tip candidates)

mxjh65ep86a087caa708, mxjhaxpr8005f068c6f4, mxl3brd76fb087d93c25, mxlxx15a5ace805fffaf (also corrected the `carried()` HIGH with executed probes), mxjxa5kgb6f06bb8cb10.

## Hold

To be walked one at a time:

1. **Recall feeds ccd013 (mxmif5jwcb052f5f265d): VALID, fixed.** `dao-recall-stx` sends the book's STX to `ccd002-treasury-mia-rewards-v3` (intended), but `SP2PABAF9FTAJYNFZH93XENAJ8FVY99RRM50D2JG9.ccd013-burn-to-exit-mia` is still an enabled extension on mainnet (redemption on, ratio 1,710 uSTX/MIA) and pays `redeem-mia` first come, first served from that treasury, so recalled STX is taken by bots in 0-2 blocks. ccd015 burns MIA itself and never calls ccd013. Fix: the activation proposal now calls `base-dao set-extension ccd013 false`; the activation test enables ccd013 in its bootstrap (as on mainnet) and asserts activation turns it off and a failed activation leaves it on. Full suite 98/98.
2. **Dust refund evicts a 10k MIA rung for 1 uSTX: VALID, fixed.** First: mxjhbhqzc3a4cefb88a8 #2 (2026-12-11 21:09); best evidence mxjpalmn4bc7690dd27a (stxer 41/41); duplicates mxjmaf4n27e291c51fc2 F2, mxjskoto0e9955a8b167 F1, mxjubybg94e607079891, mxluvsyk02d704bd4957, mxji3sxk102d86d83e96. Fix: `settle-step` skips the dust refund for rungs (`(and (< left RUNG_MIN_DEPOSIT) (not (is-rung owner)))`), so the remainder stays in the rung's reserved seat; tests updated (coverage 2, rescale A/B) to expect the remainder seated and `roll-tail` to pull it back when a round closes.
3. **Seated rung keeps its old ask after `update-par` (mxjhuagd9d8bcd66ff26, stxer 74/74): VALID, Low, documented.** Not live today: activation pushes the 10 rungs right after its `update-par`. Any future par-update proposal must push the 10 rungs in the same transaction; README design note. No contract change.
4. **Flash eviction of the worst regular offer: VALID, fixed.** First mxjk3qo30a9800a790ec; executed PoC mxjm7a2778078c30b00e. Fix: offers that evict are marked `evictor`; inside `MIN_OFFER_AGE` they cannot `cancel-offer` or raise their price per MIA (`u15015`); others unaffected. Book test covers lock, allowed same-price change, unlock after 2 blocks.
5. **Book fuzz invariant still expected the mining treasury (mxkpr9z3e97c73a5c59e): VALID, QA, fixed.** `invariant-stx-conserved` now checks the rewards treasury, matching `dao-recall-stx`; `npm run fuzz:book` 1000/1000 on the default seed. Test-only change.
