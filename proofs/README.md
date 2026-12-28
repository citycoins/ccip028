# Proof: every seller of the pool book can be paid

Lean 4 proofs about `contracts/extensions/ccd015-redemption-book-mia-stx.clar`, made with [lean-clarity](https://github.com/jakob-btc/lean-clarity) 0.4.0. Lean reads the Clarity
source itself when it builds, so a change to the contract makes the proofs run again on the new code. `sha256` of the source they were written for: `7f7765f56cf705b08738…`.

```sh
cd proofs && lake build
```

The first build also builds lean-clarity. There is no `sorry`, and the theorems use only Lean's three standard axioms (`#print axioms`).

## What is proved

| | Theorem | File |
|---|---|---|
| **Payment** | `every_seller_can_be_paid`: in every reachable state, anyone can send `claim-for` for any seller with a position. It returns `ok`, and pays exactly what the seller's next 50 fills give. Claims in a row pay the whole share, in at most (open fills) / 50 + 1 claims. | `Paid.lean` |
| **Cover** | `never_short`: in every reachable state, for each pool, the unclaimed STX of its sellers are at most `owed`, and their unsold MIA at most `mia`. The book has the STX that all pools owe, and the MIA of all pools plus `unowned-mia`. | `Paid.lean` |
| **All calls** | `all_keep`: no call breaks this, to any function of any contract, from any contract and any sender but the book, also while the book itself waits for the vault. | `Book.lean` |
| **Budget** | `clear` never spends more than the STX in the book that nobody is owed (`paid_le`, `clear_rest`). | `Level.lean`, `ClearRun.lean` |
| **One fill** | `SumAtMost.fill`: if positions add up to at most `mia-before`, their shares add up to at most `ustx`, and what they keep to at most `mia-after`. | `Model.lean` |
| **Rounding, one fill** | `fill_loss`: rounding down in one fill leaves less than one unit per seller with nobody, for the uSTX of the fill and for the micro-MIA that stay. This is no bound on the total over many fills, see below. | `Model.lean` |
| **50 fills at a time** | `share_split`: catching up in pieces gives the same as all fills at once. A sold-out position may skip later fills. | `Moves.lean` |

"Reachable" (`Reached` in `Reach.lean`) means: the book was deployed on a chain on which anything may have happened before, and then, in any order and any number of times, anyone called
anything, other contracts were deployed, and time passed.

`Example.lean` runs the real book and token once in each build, from deployment to a claim, and checks the amounts. So the theorems aren't about an empty set of states.

## What is assumed

- **Sizes** (`Small`), for the payment theorem only: the seller's position, the pool's MIA before each fill, the STX of each fill, and the number of fills are below 10^19. In millionths, that is
  10 trillion MIA or STX, over 1,000 times the most that the tests use (8 billion MIA). "Cover" needs no such limit: if a number is too large, the call aborts and changes nothing.
- **The token** is the deployed `miamicoin-token-v2`, and the DAO core is the deployed `base-dao`. Both sources are in `mainnet/`. Nothing is assumed of any other contract, including the vault, the
  developer pay and the treasuries.
- **The sender** of a transaction is never the book. A contract can't sign one.
- **STX** that the book has doesn't get less, except through its own transfers. The book never stacks.
- **The chain**: what accounts have of a token, and of STX, adds up to at most the supply, which fits 128 bits. Deployments and calls keep that, and it's proved in lean-clarity.

## Where the model differs from the chain

- **Cost** isn't modelled. That a claim over 50 fills, or a `clear` over 50 pools, fits a block is measured in the tests, not proved here.
- The book is at the placeholder address `SP000000000000000000002Q6VF78`, with the vault and the developer pay next to it, because it isn't deployed yet.
- The model is lean-clarity's reading of Clarity. [Its own list](https://github.com/jakob-btc/lean-clarity/blob/v0.4.0/docs/model.md) says what is tested against the real VM, and what is left out.
- If the call depth that a theorem is given runs out, the run is "stuck" and says nothing. The payment theorem holds for every depth from 6 on.

## What isn't proved

- That `withdraw`, `move`, `deposit` and `clear` **succeed**. It's proved that they keep every seller covered, but not when they return `ok`.
- That the price of `clear` is the right one, beyond its cost being within the budget.

- A bound on what rounding costs over many fills. It is a little more than 1 uSTX per seller and fill, because a micro-MIA that is lost to rounding would also have earned STX in later fills.
  The fuzz tests measure it. The theorems about payment and cover aren't affected: they are about the rounded amounts that the book really pays.

## Licence

`Ccd015/Mild.lean` has a theorem of lean-clarity with a small change (Copyright 2026 The lean-clarity authors, Apache License 2.0).
