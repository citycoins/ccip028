# MIA rung simulations

Both sims run on a mainnet fork (stxer). Each makes a fresh deploy from one deployer:

- ccd015 and ccd016
- the 10 rungs, `mia-rung-<bps>-v1`, all from one source
- `mia-rung-dispatch`
- the CCIP-028 proposal

Three approvers then signal, and the proposal executes.

Run with `node simulations/stxer-mia-rung.mjs` and `node simulations/stxer-mia-rung-edges.mjs`.

## Rerun after the bounty fixes (2026-12-11) — 546/546

Contracts at `20bfb32` (push capped at the 10M book max, push reprices a seated
offer, under-10k partial-fill leftovers refunded, rung print events). The
rescale sim now checks the refunded leftover instead of a dust offer.

| Sim | Result | Run |
| --- | --- | --- |
| stxer-mia-rung.mjs | 80/80 | https://stxer.xyz/simulations/mainnet/b71c9339bb3e96a1db5a168afd39c467 |
| stxer-mia-rung-edges.mjs | 78/78 | https://stxer.xyz/simulations/mainnet/f72a2cd08452f29aa42f98ca22e1545e |
| stxer-mia-rung-partial.mjs | 51/51 | https://stxer.xyz/simulations/mainnet/3f2aeb94656555e1a61a2fd1fa27c211 |
| stxer-mia-rung-paused.mjs | 62/62 | https://stxer.xyz/simulations/mainnet/ead2656d890e27202cf8302ba2a86e86 |
| stxer-mia-rung-rescale.mjs | 60/60 | https://stxer.xyz/simulations/mainnet/f0ea5def437802a935611ec30b4f738d |
| stxer-mia-rung-rescale4.mjs | 60/60 | https://stxer.xyz/simulations/mainnet/072fe2c61ccf947e1bf5c474b03131ac |
| stxer-mia-rung-dust.mjs | 56/56 | https://stxer.xyz/simulations/mainnet/9966016a3eb5f58cdc66a37cf09d260e |
| stxer-mia-rung-donations.mjs | 53/53 | https://stxer.xyz/simulations/mainnet/921016e6a2b543dafa7d6eca17f837f5 |
| stxer-mia-rung-offer-age.mjs | 46/46 | https://stxer.xyz/simulations/mainnet/aa30cbcf683d1817e9c97fa1d99a9dfe |

Clarinet SDK (`npm test`): 94/94.


## stxer-mia-rung-scale-epochs.mjs — 170/170

https://stxer.xyz/simulations/mainnet/224b6520d5eddf96016d763d42901a35

One rung (10%), 7 members, every payout checked against an exact pro-rata model.

| Area | Checked |
| --- | --- |
| Rescales | 3 in one round: scale 0 → 1 → 2 → 3, members joining, claiming and partly withdrawing between them. |
| Round changes | Round 0 sells out (index below 1e6) with 6 members left; round 1 ends when its last member withdraws. |
| Late claimer | A, who joined at scale 0, claims round 0 last after 3 rescales and 2 round changes, and takes the rest of the reserve. |
| Payouts | Every member within 4 µ of the model; the last claimer is 7 µSTX / 4 µMIA over, the others' rounding dust, as designed. |
| Totals | Members received exactly the STX that came into the book (21,874,515,507 µSTX). The rung, its reserve and every position end empty. |

## stxer-mia-rung.mjs — 80/80

https://stxer.xyz/simulations/mainnet/150b569149b33698a4a3efbd816b08b8

| Area | Checked |
| --- | --- |
| Init | Open init works once (`u7002` on a second call). A name that doesn't match the bps fails with `u7009`. |
| Seats | The book seats the 10 rungs. A clone with the same code is not seated. |
| Before execute | Dispatch deposits wait inside the rungs. Push before par places nothing. Dispatch rejects a clone (`u29104`) and a duplicate (`u29105`). A deposit over the 10M cap fails with `u7017`. |
| Execute | Par is set, then the proposal pushes the rungs. Each offer equals par × (1 − discount). An empty rung is skipped. |
| Minimums | A regular 50k MIA offer fails with `u15005`. |
| Delay and cooldown | A cross before 432 burn blocks (3 days) fails with `u15014`. A second cross right after one fails with `u15013`. |
| Fill order | A bundler at par gets nothing. The cheapest rungs (15%, then 5%) fill first, and the 2.5% rung fills halfway. |
| Claims | A's STX over 3 rungs equals its exact pro-rata share. |
| Late joiner | C joins the half-filled rung: the offer grows and is repriced. C withdraws exactly its 1M back, with 0 STX from earlier fills. |
| Withdraw | The rest goes straight back into the book. All rungs end with 0 MIA and no offer. |

## stxer-mia-rung-edges.mjs — 78/78

https://stxer.xyz/simulations/mainnet/0b246c5f9cce3d35b65525df3dd4330f

| Area | Checked |
| --- | --- |
| Dispatch errors | Empty list `u29101`. Sum below or above the total `u29102`. Zero allocation `u29103`. Non-rung `u29104`. Duplicate `u29105`. Withdraw with no position `u7006`. Deposit below the minimum `u7005`. |
| Three members, different fill levels | X deposits 1M, then 50% fills. Y deposits 1M, then 50% of the offer fills. Z deposits 1M. On withdraw, X gets 0.25M MIA plus fill 1 plus 1/3 of fill 2. Y gets 0.5M MIA plus 2/3 of fill 2. Z gets 1M and 0 STX. All exact. |
| Sell-out, then a new round | The 20% rung fills completely. Y's deposit opens round 1 (`epoch u1`) and goes back into the book. X claims its full STX from round 0 and then has no position (`u7006`). Y withdraws exactly its 1M. |
| Full book (10 slots reserved for rungs) | 40 real MIA holders place 100k at 50% par, which fills the 40 regular slots. The 2.5% rung is the worst-priced offer. An offer at 90% par (cheaper than the rung, worse than the worst regular) fails with `u15003`. An offer at 40% par evicts a regular offer, not the rung. A 5% rung, priced worse than every regular offer, still enters, for 42 offers in total. |

## stxer-mia-rung-partial.mjs — 51/51

https://stxer.xyz/simulations/mainnet/feb553e57ae8392b3f98ca468036df17

| Area | Checked |
| --- | --- |
| Partial before execute | X deposits 1M and withdraws 300k. X gets exactly 300k, and 700k is placed at execute. |
| Partial after a fill | Y adds 700k and half of the 1.4M fills. X withdraws 100k: exactly 100k MIA plus X's half of the fill. The offer goes straight back at 600k. |
| Rest | X's second withdraw returns its last 250k and no extra STX. Y gets 350k plus its half of the fill. The rung ends empty. |

## stxer-mia-rung-paused.mjs — 62/62

https://stxer.xyz/simulations/mainnet/c1abb6185eafc77cc90f42cd2c40baa8

The book is paused and then unpaused through two sim proposals, each executed by three approvers.

| Area | Checked |
| --- | --- |
| Deposit while paused | Accepted. The MIA waits in the rung and the offer stays unchanged. Push returns `(ok false)`, and a cross fails with `u15007`. |
| Withdraw covered by waiting MIA | X withdraws 500k, paid from the MIA waiting in the rung. The offer is untouched. |
| Withdraw that needs the book | Y withdraws 800k. The offer is cancelled (cancel works while paused) and can't be re-placed, so 700k waits in the rung. |
| Unpause | Anyone pushes, and 700k is back in the book. Y gets its last 200k and X its last 500k. The rung ends empty. |

## stxer-mia-rung-rescale.mjs — 58/58

https://stxer.xyz/simulations/mainnet/2da236e2b8088cb8e70b8194e8556954

| Area | Checked |
| --- | --- |
| Rescale | X's 1M is filled down to about 500 MIA. `unfilled-index` drops below `MINT_FLOOR`, so `sync` rescales (scale 1, shares ÷ 1000). Y then joins with 1M, and half of the grown offer fills. X gets half of its ~500 MIA plus fill 1 plus its share of fill 2. Y gets half its 1M plus its share of fill 2. Both match within a few micro units. |
| Sold out below 1 MIA | X's 1M is filled down to about 0.5 MIA. Y's deposit closes that round and opens round 1, placing 1M. X claims the closed round: all its STX plus the 0.5 MIA leftover. Y withdraws exactly 1M. |

## stxer-mia-rung-dust.mjs — 56/56

https://stxer.xyz/simulations/mainnet/6d58ae192cbd92789a5064dd10bf39ae

| Area | Checked |
| --- | --- |
| Uninitialized rung at execute | The 3750 rung is left uninitialized. Activation still succeeds, because each push is wrapped in `is-ok`. A direct push on it fails with `u7003`. |
| Under 10k | X deposits 5k before execute. At execute it isn't placed (under `MIN_MARKET`). Y adds 3k (8k total), still waiting. Z adds 2k, reaching 10k, and it's placed. |
| Dropping under 10k | X withdraws its 5k. The 5k left can't go back in the book and waits in the rung. Y and Z withdraw exactly 3k and 2k. |
| Full book, entering | 40 regular offers at 50% par fill the regular slots, and a 41st at the same price fails with `u15003`. Rungs at 90% and 65% par still enter, because 10 slots are reserved for rungs. |

## stxer-mia-rung-donations.mjs — 53/53

https://stxer.xyz/simulations/mainnet/73804c431436ff44ed253fab6391e174

| Area | Checked |
| --- | --- |
| STX sent straight to a rung | 1000 STX is treated as proceeds and goes to the members at that moment: X and Y get 500 each. Z, who joined after, gets 0. |
| MIA sent straight to a rung | 30k MIA is pushed into the book with the rest. After a half fill, X, Y and Z each withdraw an equal 505k MIA and an equal STX share, and the rung ends with 0 MIA. A gift can't be stolen and doesn't break the accounting. |

## stxer-mia-rung-rescale4.mjs — 60/60

https://stxer.xyz/simulations/mainnet/be647bad25ef4b8bddb2b289f15b4f46

| Area | Checked |
| --- | --- |
| 4 rescales, inactive member | Five members join one after another, and each fill leaves the rung near empty, so `scale` goes 1 → 2 → 3 → 4. X, who never acts after joining, claims at the end: the full first fill plus its tiny later share, within 1 STX of exact. Its MIA back is dust. Every later member gets its exact share, and the rung ends with 0 MIA. Jing's 3-step carry limit costs an inactive member less than 1 STX here. |

## stxer-mia-rung-offer-age.mjs — 46/46

https://stxer.xyz/simulations/mainnet/d36f2eaf6ee21de3d9204fdace62eec4

The fix for the one-transaction evict-and-cross at par (bounty submission mxig3rdxa900558df0f9): a regular offer can only fill 2 burn blocks after it was placed or changed. Rungs are exempt.

| Area | Checked |
| --- | --- |
| Fresh offer at par | Attacker X places 1M at par in the same block as the cross, so it isn't fillable yet. The cross fills the 5% rung and honest Y (99% par, 2 blocks old) and pays X nothing, even with STX left over. |
| change-offer | Repricing restarts the clock. X becomes fillable 2 burn blocks later and fills on the next cross. |

## Totals

| Sim | Result |
| --- | --- |
| stxer-mia-rung.mjs | 80/80 |
| stxer-mia-rung-edges.mjs | 78/78 |
| stxer-mia-rung-partial.mjs | 51/51 |
| stxer-mia-rung-paused.mjs | 62/62 |
| stxer-mia-rung-rescale.mjs | 58/58 |
| stxer-mia-rung-dust.mjs | 56/56 |
| stxer-mia-rung-donations.mjs | 53/53 |
| stxer-mia-rung-rescale4.mjs | 60/60 |
| stxer-mia-rung-offer-age.mjs | 46/46 |
| **All** | **544/544** |
