# CCIP-028: Direct Execute activation

This package connects MiamiCoin's sBTC rewards to an STX-denominated redemption book that burns the MIA it purchases, except the first 20M MIA, which pay the two developers (below).
Deploy the developer-pay contract, vault, book and activation proposal from the same address, in that order, then have the existing DAO approvers signal the proposal through Direct Execute.
The proposal requires no tokenholder ballot and preserves Direct Execute's approval threshold and sunset.
It initializes a formula-based par, enables treasury funding for the vault, and fixes the launch configuration with a zero Pyth fee budget.
After activation, anyone can submit the funding, conversion and redemption calls; recurring execution still needs a caller or runner.
Activation itself moves no funds: it only sets par, the vault settings and the treasury permission.
The CCIP text is updated in [citycoins/governance#57](https://github.com/citycoins/governance/pull/57).

## Contracts

| Deploy order | Source | SHA-256 | Purpose |
| --- | --- | --- | --- |
| 1. Developer pay | `contracts/extensions/ccd015-dev-pay-mia.clar` | `04b3dd3733f798ffb6542d36fe214735a7c51665ecd2440ad3c43e92c5cf5fc2` | Receives the first 20M MIA the book buys; from Bitcoin block 1,006,600 pays them half to each developer. No admin (each developer can move their own payout address: propose, then confirm), not a DAO extension |
| 2. Vault | `contracts/extensions/ccd016-swap-vault-mia-v2.clar` | `ebb88f4e2d65d57b3ff7d26ed219426a1908c098950713c42014d1c658d4050c` | Converts treasury sBTC through Jing and forwards STX only to the book. Deployed before the book: the book's `clear` calls its `fuel-fair-book` |
| 3. Book | `contracts/extensions/ccd015-redemption-book-mia-stx.clar` | `1ed608076ed17a8830e1b498451b13521fef487590e41e665b480badfcaea094` | Buys MIA from 50 price pools at or below par in a weekly uniform-price auction; sends the first 20M MIA to the developer-pay contract and burns the rest |
| 4. Proposal | `contracts/proposals/ccip028-activate-mia-fair-redemption.clar` | `c18713895a5a14ca12e34c3c058ed6015fff09583b832dbdcf102143dc85f72e` | Activates the book and vault through the existing DAO |

All four deploy as **Clarity 7**. Epoch 4.1 activates at Bitcoin block 979,500 and from then on
mainnet rejects a deploy that pins a Clarity version: every new contract gets the epoch default,
Clarity 7 (before that block it is Clarity 6, and Clarity 7 is refused). The tests and
`clarinet check` run the sources as Clarity 7 in Epoch 4.1; they need no change for it.

All four must use the **same deployer**, with these contract names:
relative references bind the book's developer-pay recipient, the vault's STX destination and the
proposal's targets to that deployer. Everything else is a fully qualified mainnet reference: the DAO and rewards treasury
at `SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH`, and the live Jing
`SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.markets-sbtc-stx-jing-v6-5` and
`.swap-router-sbtc-stx-jing-v6-1` (deployed bytes `2e838afd…` and `9a047f84…`). Nothing else
has to be deployed first. The hashes are pinned in `tests/source-hashes.json`; the tests and
simulations refuse other bytes.

## Before the launch

Status on 2026-12-31. A deployed contract can't be changed, so these have to be settled **before the deploy**:

- [x] The epoch length (1,008 blocks), the freeze (144 blocks) and the pool step (1% of par, 50 pools): final.
- [x] `jing-place` adds nothing under 10,000 sats to an ask (`u16051`). Before, anyone could add 1 sat again and
  again, and the vault would have paid a Pyth fee each time.
- [x] The proposal shuts off the earlier deployment (below).
- [x] The review of the book's fill records, by Rapha.
- [x] The deployer: `SP28C2FPGX6QXP828163SCNH67965APA2GATSHM1A`. On 2026-12-31 all four names are free there. It still needs
  0.074228 STX, the four minimum fees; it has no role afterwards and can end at 0.
- [ ] The CCIP text in the governance repository, with the final hashes.

**The earlier deployment must not be activated.** `SP287ZSWRHF9NJEM0RE4SC5E9X6MVQCA8DTTQCC1P` has an older vault, book and
proposal under the same names, so it can't be the deployer again. Its proposal already has **one of the three signals**
(`SPN4Y5Q…`), and Direct Execute can't take a signal back. Until this launch, two more would turn on a different book,
and its vault could then take the rewards treasury's sBTC. Approvers must check the address in the call. Once this
proposal has run, the earlier one fails with `u28001`.

**Direct Execute ends at tenure height 277,428**, about 14 March 2027. The third signal has to come before that.

## The book: price pools

The book sells MIA in price pools through a weekly uniform-price auction; see
[SPEC-ccd015-pool-book.md](SPEC-ccd015-pool-book.md).

- 50 pools priced relative to par (100% down to 51%), any number of sellers per pool: nobody can
  be evicted or crowded out.
- `clear` (anyone) runs once per epoch (1,008 Bitcoin blocks), cheapest pool first; every filled
  seller is paid the clearing pool's price; the clearing pool fills pro-rata. The first epoch
  opens with activation's `update-par`, a full week before the first clear.
- The last day before the close is a freeze: deposits and moves to a cheaper pool only, no
  withdrawals. A `move` sends the seller's MIA out and back, so wallets and bots add a
  post-condition on the seller's MIA (and the book's) for it, as for a deposit: a contract the
  seller calls cannot move their position unseen. Sellers claim their STX at any time, or anyone claims for them (`claim-for`,
  `claim-many`: the STX only goes to the owner).
- Cost: a clear that fills all 50 pools uses under 0.8% of every tenure limit, and `claim-many`
  for 50 sellers 1.02% of the read limit (see the spec's Costs section). The cost
  grows with the pools filled, not with the number of sellers.
- `dao-recall-stx` sends the unspent budget, never sellers' unclaimed STX, to the rewards
  treasury. The book never sends STX to the mining treasury.
- **Developer pay.** The first 20M MIA the book buys are not burned: `clear` sends them to the
  developer-pay contract (`ccd015-dev-pay-mia`), which pays them to the two developers, rapha.btc
  (`SP3PG1594FP1PS252REV00W2SB08VQ0PTZRJ872SG`) and friedger.btc
  (`SP3ESHH5K4RDSN7Z0CE1X4S674FT85HZW7DAR1HT0`), half each. From Bitcoin block 1,006,600 (about
  mid-June 2027) anyone can call its `pay-devs` to pay out what it holds. Everything bought after the
  first 20M is burned, as is MIA that rounding leaves to nobody. What sellers are paid does not change; the DAO's STX buys these MIA like any
  others, at the clearing price: about 40,850 STX at today's par, or about 20,830 STX if all of it clears
  at 51% of par. 20M MIA is 0.4% of the 5.01B supply. The cap and the date are
  constants, and the DAO cannot cancel or redirect the pay once the proposal executes. Each developer
  can move their own half, and only that half, to a new address: the current address proposes it, the
  new one confirms (for example a post-quantum address of the draft SIP,
  [sips#287](https://github.com/stacksgov/sips/pull/287), once its hard fork is live). So the addresses above are where the pay
  starts, not necessarily where it ends: `ccd015-dev-pay-mia` `get-info` shows the current ones. Since these MIA
  stay in supply, par for the remaining holders is a little lower than with a full burn.
- The proposal also turns CCD013 off (below).
- Bots (dry run by default, `--broadcast` to send):
  - `bots/redeem-arb.mjs` buys MIA on ALEX in the freeze, deposits it into the pool that pays it
    the most (the book's clearing rule, run locally), then clears and claims;
  - `bots/claim-bot.mjs` clears after the close and pays every seller with STX to collect,
    50 per `claim-many`; it finds sellers from the book's `deposit` events.

## Mainnet deployment

`deploy/check.mjs` is read-only: it detects the stage from the chain and checks what each step
below needs (local bytes, the live Jing and DAO contracts, approvers and threshold, Direct
Execute's sunset, then the deployed bytes and state). Run it before and after every step.

1. **Install Clarinet 4.3.0 or later.** Older ones take the earlier deployment, which the proposal calls, for an
   Epoch 4.0 contract, and `clarinet check` and the plan fail with "use of unresolved contract".
   **Fund the deployer**, `SP28C2FPGX6QXP828163SCNH67965APA2GATSHM1A` (`<DEPLOYER>` below), with exactly the four fees:
   0.074228 STX at the minimum of 1 micro-STX per byte (`deploy/check.mjs` computes it). It has no role after the deploys
   and ends at 0. The minimum can mean a longer wait, and raising a fee needs more STX. Deploy after block 979,500 (`deploy/check.mjs` shows
   how far away it is). Then:

   ```bash
   npm ci
   npm test                                   # local suites on the pinned sources
   clarinet check                             # sources against the live mainnet contracts
   node deploy/check.mjs <DEPLOYER>           # stage predeploy: all ok
   DEPLOYER=<DEPLOYER> node simulations/stxer-ccip028-activation.mjs   # fork rehearsal from that address
   ```

2. **Deploy** developer pay, vault, book, proposal, in that order, either with Clarinet:

   ```bash
   cp settings/Mainnet.example.toml settings/Mainnet.toml    # gitignored; set the deployer's mnemonic
   clarinet deployments generate --mainnet --medium-cost     # deployments/default.mainnet-plan.yaml
   # review the plan: expected-sender = <DEPLOYER>, four contract-publish, clarity-version 7, epoch 4.1
   # (before block 979,500 Clarinet refuses: "cannot publish Clarity 7 in epoch 4.0")
   # set each `cost:` to the minimum that deploy/check.mjs prints: Clarinet's own fees can be too low, and nodes
   # reject those. Do not regenerate the plan after that.
   node deploy/check.mjs <DEPLOYER>                          # also checks the plan
   clarinet deployments apply --mainnet -d --no-dashboard    # -d uses the plan on disk
   ```

   or from a wallet, pasting each file's exact bytes under its contract name; the wallet must send
   the deploy without a Clarity version (Epoch 4.1 rejects a pinned one).
   The deployed hash must equal the pin; a wallet that changes whitespace breaks it.

3. **Verify** with `node deploy/check.mjs <DEPLOYER>` (stage deployed): the four hashes match,
   Clarity 7, the vault points at this deployer's book and the live market/router, par 0, no
   epoch yet, Pyth fee 0, vault not yet an extension. Publish the deployer and the four txids.

4. **Approvers signal** (next section). After the third signal, `node deploy/check.mjs
   <DEPLOYER>` (stage activated) checks the execution, the vault's extension status, the
   treasury's sBTC allowance, par, the book's minimum deposit and epoch, and every vault setting.

## What the proposal does atomically

- Requires **both** `contract-caller` and `tx-sender` to be the mainnet `base-dao`.
- Rejects a book whose par has already been initialized, including activation
  through a separately deployed copy of the proposal.
- Enables **only CCD016** as a DAO extension, which lets its fixed funding path
  withdraw sBTC from the rewards treasury. This is a DAO extension authorization,
  not a token-scoped capability: review the deployed vault's complete code before granting it.
- Turns **CCD013** (`ccd013-burn-to-exit-mia`) off. It pays first come, first served from the
  rewards treasury at a fixed ratio, and that is where `dao-recall-stx` and the vault's STX exit
  return STX; the book becomes the only redemption path and returned STX stays parked for the DAO.
  A later proposal can turn it back on.
- Shuts off the **earlier CCIP-028 deployment** (`SP287ZS…`): pauses its book and sets that book's par. The earlier
  proposal runs only at par 0, so its third signal fails from then on. The pause comes with it because a par alone
  would open that book for offers. Its vault is set to disabled too, which matters only if the earlier proposal has
  already run; offers in its book can still be cancelled then.
- Ensures the rewards treasury allows the sBTC token. An existing allowance is harmless.
- Sets the launch parameters below, snapshots par using CCD015's own formula,
  and unpauses the book.
- Does not transfer funds or perform swaps. An empty rewards treasury or unavailable
  price feed does not prevent activation. A failed initialization rolls back all
  changes, the DAO execution record and the final approver signal.

Neither the book nor the proposal receives permanent DAO extension privileges.
The CCD013 ratio and treasury principal, the mining treasury and the governance approvers
are not modified.

| Setting | Activation value |
| --- | --- |
| Maker window | 288 Bitcoin burn blocks |
| Placement floor leeway | 1,000 bps (10%) |
| Router slippage | 100 bps (1%) |
| Router chunk cap | 1,000,000 sats (0.01 sBTC) |
| Maker spread | +1 bp over the mid |
| DIA agreement band | 1,000 bps (10%) |
| Router cooldown | 1 Bitcoin burn block |
| DAO-only no-Pyth emergency slippage | 1,000 bps (10%) |
| Pyth fee budget | **0 micro-STX**, matching the zero-fee launch assumption |
| Minimum deposit | 10,000 MIA (`u10000000000`) |
| Par | Snapshot of mining treasury + PoX-5 staking backing, divided by combined MIA v1/v2 supply |

## Approver handoff

Before deploying, confirm the referenced mainnet contracts and active Clarity
version/epoch support these exact sources. Record the chosen deployer and the
hash of each deployed source. Verify the deployed proposal targets the intended
book/vault, the book's par is still zero, and the Pyth fee is still zero.

Before signaling, read `get-signals-required` and `is-approver` on
`SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.ccd001-direct-execute`, and verify its
`sunsetBlock` is still valid under that deployed contract's block-height semantics.
Also confirm Direct Execute is enabled in `base-dao.is-extension`.
The tests use three distinct approvers from five; the production proposal does
not assume or change those numbers. The mainnet-fork rehearsal below confirmed
the live 3-of-5 configuration and an open sunset at its pinned block. Recheck
these settings immediately before deployment/signaling.

Each authorized approver signs this exact call using their own wallet:

```text
contract: SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.ccd001-direct-execute
function: direct-execute
argument: '<DEPLOYER>.ccip028-activate-mia-fair-redemption
```

`<DEPLOYER>` is a transaction-entry placeholder, not a source replacement.
Do not call the proposal's `execute` directly. The threshold-reaching signal
causes CCD001 -> base-dao -> proposal.execute automatically. Duplicated signals
do not increase the count. After success, verify `base-dao.executed-at`, the
vault's extension status, treasury sBTC allowance, book par and vault configuration.

## Permissionless operation after activation

| When | Call | Effect |
| --- | --- | --- |
| Staking contract holds rewards | Existing CCD014 `forward-rewards` | Moves sBTC to the rewards treasury |
| Rewards treasury holds sBTC | CCD016 `fund-from-treasury` | Pulls treasury sBTC and opens/joins a batch according to the vault clock |
| Maker window is open and vault holds sBTC | CCD016 `jing-place(update)` | Places a pegged ask at mid + 1 bp, subject to its floor. To an ask that is there already, it adds 10,000 sats or more |
| Window elapsed and order remains | CCD016 `jing-reclaim` (no price needed) | Returns remaining book sBTC to the vault |
| Window elapsed and vault holds sBTC | CCD016 `router-swap(update)` | Sells a bounded chunk at the oracle-derived floor; repeat as needed with cooldown |
| Vault holds STX | CCD016 `fuel-fair-book` | Transfers STX to CCD015 (optional: `clear` does it too) |
| The epoch has closed (weekly) | CCD015 `clear` | Pulls the vault's STX, then with 1 STX or more buys from the pools cheapest first at one price, sends the first 20M MIA to the developer-pay contract, burns the rest and opens the next epoch |
| A clear paid sellers | CCD015 `claim-many` (or each seller's `claim`) | Pays each seller its STX |
| From Bitcoin block 1,006,600, the developer-pay contract holds MIA | `ccd015-dev-pay-mia` `pay-devs` | Pays what it holds, half to each developer |

Fetch a current signed Pyth Lazer update for price-bearing calls. A price or
liquidity failure is a reason to retry later, not to lower guards automatically.
No keeper receives a key or destination-setting privilege. DAO-only recovery
and configuration changes require a separately authorized proposal.

## Verification

```bash
npm ci
npm run test:activation
```

Requires Python 3 and Node.js. Fourteen Vitest cases ([tests/activation](tests/activation/activation.test.ts))
cover direct/proxy authorization, a 3-of-5 signal sequence, duplicate signals,
activation with/without rewards, replay protection, reinitialization refusal,
sunset enforcement, atomic rollback/retry, retained admin gates, the funding ->
maker placement -> window expiry -> router swap -> STX book -> weekly clear -> MIA burn flow,
the DAO recalls (bounty mw4761), and shutting off the earlier deployment (its exact mainnet sources),
before and after its own proposal has run.

base-dao, ccd001-direct-execute and ccd002-treasury-mia-rewards-v3 are loaded from
mainnet as Clarinet requirements (fresh state at their mainnet principals), so their
real authorization logic runs, including the treasury's asset allowlist and
withdrawal checks. The book, vault and proposal are the exact pinned sources, with
mainnet principals rebound in generated files only. The sBTC/MIA ledgers, market,
router, oracles and backing balances are fixtures. This suite does not exercise
live AMM liquidity, the live signers or mainnet state.
Source hashes are emitted into `tests/.build/activation/source-hashes.json`.

## Mainnet-fork activation rehearsal

[stxer run: 11247ffe7af1147e9d2d22c2e4ace3c9](https://stxer.xyz/simulations/mainnet/11247ffe7af1147e9d2d22c2e4ace3c9): **80/80 checks passed**
(2026-12-31, `DEPLOYER=SP28C2FPGX6QXP828163SCNH67965APA2GATSHM1A node simulations/stxer-ccip028-activation.mjs`, stxer 0.13), on the pinned sources and in Epoch 4.1.
Parent Stacks block **9870822**, hash
`0x0befb4152809a08823dc9541ea828f04b4a1b548a38e8ef936508acedb286999`; the result artifact
([result.json](simulations/results/ccip028-activation/result.json)) records the full block metadata,
source hashes, signed Pyth updates and transaction receipts.

Developer pay, vault, book and CCIP-028 were deployed, in that order, from the
real deployer address, `SP28C2FPGX6QXP828163SCNH67965APA2GATSHM1A`, using the exact repository bytes pinned in
`tests/source-hashes.json`. The vault runs against the live `markets-sbtc-stx-jing-v6-5` and
`swap-router-sbtc-stx-jing-v6-1`.
All five real approvers were recognized by the live Direct Execute contract;
the simulated signals from `SP7DGES…`, `SP3YYGC…` and `SPN4Y5Q…` activated the
proposal on the third signal. The vault remained disabled after the first two.
The earlier deployment is the live one, with its live signal: after the activation its second
signal still counted, and its third failed with `u28001`.
No DAO, treasury, token, oracle, market or router code was patched, and no
privileged state was injected through Eval. Eval steps only read state.

| Assertion | Observed result |
| --- | --- |
| Par | **2,042.49 STX per 1,000,000 MIA** |
| Rewards-v3 allows sBTC | Yes |
| Vault is a DAO extension | Yes |
| Book unpaused | Yes |
| Earlier deployment (`SP287ZS…`) | Its proposal cannot run (`u28001`), its book is paused, and its vault cannot take the treasury's sBTC (`u2000`) |
| Minimum deposit | 10,000 MIA |
| Leeway / Pyth fee budget | 1,000 bps / 0 micro-STX |
| Placement and settlement | 100,000 sats rested on the live Jing market |
| Window expiry | 289 synthetic Bitcoin blocks, with the configured 288-block window unchanged |
| Reclaim and router swap | 100,000 sats reclaimed; router v6-1 sold all of it inside the floor for 272.864896 STX |
| Book funding | All 272.864896 STX forwarded to the book |
| First epoch | Closes 1,008 Bitcoin blocks after activation; `clear` before that is refused (`u15032`); withdrawals are refused in the freeze (`u15031`) |
| Clear | Pool 49 (51% of par) cleared: all 100,000 MIA for 104.166 STX. They are the book's first MIA, so they went to the developer-pay contract and none was burned; its `pay-devs` is refused before Bitcoin block 1,006,600 (`u15016`) |
| Claim | A stranger's `claim-for` paid the seller exactly 104.166 STX; the other 168.698896 STX stay in the book for the next epoch |

The rewards treasury was empty at the pinned block, so an existing sBTC holder
transferred 100,000 sats into it **on the fork**. An existing MIA holder deposited
100,000 MIA into pool 49. These are scenario inputs, not observed pending rewards
or a production redemption price. Both token balances and the developer-pay contract's MIA use
the real mainnet contracts. The placement required the market keeper's separate
`settle-token-x-deposit` call before the deposit rested.

The simulation uses unsigned impersonated senders; it is not evidence of actual
approver consent and moves no mainnet assets. The synthetic burn blocks use
one-second intervals so real signed Pyth updates remain usable. This exercises
the full block-height expiry and the week-long epoch but does not model price or
liquidity changes over that time. The onchain DIA state and signed Pyth updates were
used without an oracle override.

Re-run from the repository root with Node.js and `stxer` 0.13 (its deploys carry no Clarity
version, so a fork in Epoch 4.0 deploys Clarity 6 and a fork from block 979,500 on Clarity 7):

```bash
node simulations/stxer-ccip028-activation.mjs
```

`DEPLOYER=<address>` deploys from that address instead of `SPV9K21…`. Optional
`SIM_BLOCK_HEIGHT` pins a chosen recent parent; the default is the latest
API height minus 600 Stacks blocks. Fresh signed Pyth updates and live liquidity
can change the amounts on a new run. `SIM_RESULTS_DIR` selects a separate output
directory; the default artifact is
`simulations/results/ccip028-activation/result.json`. The raw updates and receipts
there are for inspection, not guaranteed replay at a new block.

## Governance

The CCIP text was merged with https://github.com/citycoins/governance/pull/53 and describes the earlier
book. https://github.com/citycoins/governance/pull/57 describes this one; it needs the final hashes
and must be merged before approvers signal. The review history is in https://github.com/citycoins/protocol/pull/92.
