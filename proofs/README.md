# Proofs: every seller of the pool book can be paid and can leave, and nobody can block `clear`

Lean 4 proofs about the book (`ccd015-redemption-book-mia-stx.clar`), the developer pay (`ccd015-dev-pay-mia.clar`) and the swap vault (`ccd016-swap-vault-mia-v2.clar`) in
`contracts/extensions`, made with [lean-clarity](https://github.com/jakob-btc/lean-clarity) 0.5.0. Lean reads the Clarity source itself when it builds, so a change to a contract makes the proofs
run again on the new code. `sha256` of the book's source that they were written for: `63d8518e85e63a1b3c93…`.

```sh
cd proofs && lake build
```

The first build also builds lean-clarity. There is no `sorry`, and the theorems use only Lean's three standard axioms (`#print axioms`).

## What is proved

### The book

| | Theorem | File |
|---|---|---|
| **Payment** | `every_seller_can_be_paid`: in every reachable state, anyone can send `claim-for` for any seller with a position. It returns `ok`, and pays exactly what the seller's next 50 fills give. Claims in a row pay the whole share, in at most (open fills) / 50 + 1 claims. | `Paid.lean` |
| **Cover** | `never_short`: in every reachable state, for each pool, the unclaimed STX of its sellers are at most `owed`, and their unsold MIA at most `mia`. The book has the STX that all pools owe, and the MIA of all pools plus `unowned-mia`. | `Paid.lean` |
| **All calls** | `all_keep`: no call breaks this, to any function of any contract, from any contract and any sender but the book, also while the book itself waits for the vault. | `Book.lean` |
| **Budget** | `clear` never spends more than the STX in the book that nobody is owed (`paid_le`, `clear_rest`). | `Level.lean`, `ClearRun.lean` |
| **One fill** | `SumAtMost.fill`: if positions add up to at most `mia-before`, their shares add up to at most `ustx`, and what they keep to at most `mia-after`. | `Model.lean` |
| **Rounding, one fill** | `fill_loss`: rounding down in one fill leaves less than one unit per seller with nobody, for the uSTX of the fill and for the micro-MIA that stay. The next row has the total over many fills. | `Model.lean` |
| **Rounding, all fills** | `rounding_loss`: in every reachable state, a seller with `n` open fills, at least one, has lost less than `n · (1 + p)` uSTX to rounding. `p` is the highest price of these fills in uSTX per micro-MIA, and the micro-MIA lost to rounding are counted at that price. `rounding` says the same for any row of fills, and claims in between don't add to it, because `n` counts fills. | `Rounding.lean` |
| **Never above par** | `clear_at_par`: whoever calls `clear`, and whether it works or fails, each new fill paid at most the par that the book had before, and no earlier fill changes. `fills_only_clear`: no other function of the book writes fills. So `p` above is at most the highest par of these clears. At a par of 0.00204249 STX per MIA, rounding costs a seller less than 1.0021 uSTX per fill. | `Rounding.lean` |
| **50 fills at a time** | `share_split`: catching up in pieces gives the same as all fills at once. A sold-out position may skip later fills. | `Moves.lean` |
| **Leaving** | `every_seller_can_leave`: in every reachable state, if the book is paused or there is no freeze, at most (open fills) / 50 + 1 claims and then one `withdraw` give a seller with unsold MIA the whole share: all the STX, and all that MIA. The freeze must not start before the `withdraw`. A seller whose MIA is all sold needs only the claims: there is nothing left to withdraw, and `withdraw` returns an error. | `Leave.lean` |
| **Deposit** | `deposit_works`: `deposit` returns `ok` whenever its own rules allow it (`MayDeposit`): not paused, par set, a pool below 50, at most 10 million MIA that the seller has, at least the minimum deposit with what is there already, at most 50 fills behind, and no unsold MIA in another pool. All the seller's MIA is then in that pool, exactly the new amount left the seller, and the STX earned so far is paid. | `Enter.lean` |
| **Move** | `move_works`: `move` returns `ok` whenever its own rules allow it (`MayMove`): not paused, another pool below 50, something unsold, at most 50 fills behind, and in a freeze only to a cheaper pool. All the unsold MIA is then in the new pool, the STX earned so far is paid, and nobody's own MIA balance is changed. | `Enter.lean` |
| **Nobody else** | `Placed`: a deposit or a move changes no other seller's position and no fill. The position starts at the pool's next fill, so no earlier fill counts for it. | `Placed.lean` |
| **`clear` works** | `clear_always_works`: if the book isn't paused, an epoch has started and its window is over, `clear` returns `ok`, whoever sends it, also if the vault has no STX to give. `sellers_cannot_block`: no call of a seller (`deposit`, `withdraw`, `move` and the claims) changes that. | `ClearAlways.lean` |
| **Refusals** | `deposit_refused`, `withdraw_refused`, `move_refused`, `clear_refused`: a call that breaks one of its rules fails and changes nothing, whether a user or another contract calls the book. The rules are the same lists as in the rows above (`DepositRules`, `MayLeave`, `MoveRules`, `Due`). So in a freeze no `withdraw` works unless the book is paused, and no `move` to a more expensive pool. No deposit is over 10 million MIA, no deposit or `withdraw` leaves a position below the minimum deposit, and no `clear` works while the window is open. | `Refused.lean`, `Rules.lean` |
| **DAO only** | `book_dao_only`: `set-paused`, `dao-recall-stx`, `set-min-deposit` and `update-par` fail and change nothing, unless the DAO is the sender or the caller is an extension that is enabled. | `DaoOnly.lean` |

### The developer pay

| | Theorem | File |
|---|---|---|
| **At most 20 million MIA** | `clear_always_works` and `dev_cap`: the developers get the first 20 million MIA of all that is ever bought, and no more. Everything else is burned. Only `clear` changes that count (`bought_only_clear`). | `ClearAlways.lean`, `DaoOnly.lean` |
| **Not before block 1,006,600** | `locked`: `pay-devs` returns an error. `developers_wait`: no transaction at all, to any contract, lowers the MIA held. | `Developers.lean`, `DevHeld.lean` |
| **Half each** | `pays_half`: from that block on, `pay-devs` pays out everything, half to each. With an odd number, Friedger's half has the one micro-MIA more. | `Developers.lean` |
| **Two steps to a new address** | `propose_…`, `confirm_…`: only the current developer can propose an address, and only that address can confirm it. | `Developers.lean` |

### The swap vault

| | Theorem | File |
|---|---|---|
| **DAO only** | `vault_dao_only`: the nine settings, `dao-recall-sbtc`, `dao-reclaim`, `jing-refloor`, `jing-take`, `router-swap-split`, `router-swap-split-dia` and `sweep` fail and change nothing for anyone else. | `DaoOnly.lean` |
| **What anyone can take** | `anyone_takes`: one call by anyone else takes at most two oracle fee budgets of STX and at most `max-chunk-sats` plus twice the market's minimum of sBTC, whatever the router does. Two functions are different on purpose: `fuel-fair-book` sends the STX to the book, and `jing-place` offers the sBTC on the market in the vault's name. | `VaultSafe.lean` |
| **Where it goes** | `vault_blocks`: the list of all twelve `as-contract?` blocks, with the assets each allows and the one call it makes: to the market, the router, the rewards treasury or the book, or for the price. | `Blocks.lean` |
| **Allowances hold** | `block_caps`: an `as-contract?` block never takes more STX or tokens from its contract than it allows, whatever is called inside. This is about any contract, not only the vault. | `Flow.lean` |
| **To the book** | `fuel_run`: with more STX in the vault than the fee budget, `fuel-fair-book` leaves exactly that budget and sends the rest to the book. Otherwise it returns an error and changes nothing. It never aborts. | `Fuel.lean` |

"Reachable" (`Reached` in `Reach.lean`) means: the book was deployed on a chain on which anything may have happened before, and then, in any order and any number of times, anyone called
anything, other contracts were deployed, and time passed.

`Example.lean` runs the real book and token once in each build, from deployment to a claim, and checks the amounts. It also checks calls that the book has to refuse, at the exact limits. So the theorems aren't about an empty set of states. `ExampleVault.lean` does the same with the real vault, developer pay, market and sBTC.

## What is assumed

- **Sizes** (`Small`), for payment, leaving, deposits and moves: the seller's position, the pool's MIA before each fill, the STX of each fill, and the number of fills are below 10^19. In millionths, that is
  10 trillion MIA or STX, over 1,000 times the most that the tests use (8 billion MIA). For a deposit and a move, the new pool's count of sellers is below 10^19 too. "Cover", the two rows about rounding and par, and the refusals need no such limit: if a number is too large, the call aborts and changes nothing.
  For `withdraw`, leaving and moves, the Bitcoin block height plus 144 has to fit 128 bits.
  `clear` has its own limits (`Sizes`): par and the supplies of MIA and STX are at most 10^19, and the counters and the clock at most 10^38.
- **The vault is there** (`VaultUp`), for `clear`: the vault and the market are deployed (so the vault's settings and its batch clock have values), and the vault's sBTC fits 128 bits.
- **The token** is the deployed `miamicoin-token-v2`, and the DAO core is the deployed `base-dao`. For payment, cover, leaving, deposits and moves, nothing is assumed of any other contract, including the vault, the
  developer pay and the treasuries.
- **For `clear`, the developer pay and the vault**, the contracts that they call are the deployed ones too: sBTC, the Jing market v6-5 and its RFQ desk, the DIA and Pyth Lazer oracles, and the rewards
  treasury, and for `update-par` the first MIA token. Their sources are in `mainnet/`, unchanged. The router, and the pools it trades with, can be any code.
- **The DAO** itself, and the extensions that it enables, can do all that the DAO-only functions do.
- **A transaction starts with nothing sent**, for deposits and moves. The VM adds up what a sender sends of a token in one transaction, and that sum has to fit 128 bits. In the model it would go on
  over transactions, so the theorems say `s.moved = []`. No state is left out by that (`Reached.fresh`).
- **The sender** of a transaction is never the book. A contract can't sign one.
- **STX** that the book has doesn't get less, except through its own transfers. The book never stacks.
- **The chain**: what accounts have of a token, and of STX, adds up to at most the supply, which fits 128 bits. Deployments and calls keep that, and it's proved in lean-clarity.

## Where the model differs from the chain

- **Cost** isn't modelled. That a claim over 50 fills, or a `clear` over 50 pools, fits a block is measured in the tests, not proved here.
- **Post-conditions** aren't modelled. `move` sends the MIA to the seller and straight back, so a wallet transaction in deny mode needs a post-condition for that MIA. Without it the transaction fails,
  although `move` itself returns `ok`.
- The book is at the placeholder address `SP000000000000000000002Q6VF78`, with the vault and the developer pay next to it, because it isn't deployed yet.
- The model is lean-clarity's reading of Clarity. [Its own list](https://github.com/jakob-btc/lean-clarity/blob/v0.5.0/docs/model.md) says what is tested against the real VM, and what is left out.
- If the call depth that a theorem is given runs out, the run is "stuck" and says nothing. The payment theorem holds for every depth from 6 on.

## Known and intended: `update-par` can change par in the freeze

The DAO and any extension that it has enabled can call `update-par` at any time, also in the freeze. The caller can't choose par: it's always the treasury's STX divided by the MIA supply. It reprices every pool, and the next `clear` pays by the new par. So a seller who can't leave any more may be
paid by another par than the one they saw. `update-par` usually raises par: MIA that is bought and burned leaves less MIA for the same treasury. Lowering par would require a vote, and it's assumed that the book
would then be replaced. The contract has no check against a lower par.

**This isn't a finding for a bounty**, whether par goes up or down, and whether the DAO or an enabled extension calls it. A way for anyone else to call `update-par` would be one.

## What isn't proved

- That `claim-many` succeeds. It keeps every seller covered, and `claim-for` for each seller is proved to pay.
- Which error a refused call returns. The theorems say that it fails, and the tests check the number.
- That the price of `clear` is the right one, beyond being at most par and its cost being within the budget.
- That the vault sells at a good price, so what the checks on the oracle price and the floors are worth. Nor that the market gives back what the vault placed there.
- That the vault's settings stay within their limits, or that the DAO chooses good ones.

## Licence

`Ccd015/Mild.lean` has a theorem of lean-clarity with a small change (Copyright 2026 The lean-clarity authors, Apache License 2.0).
