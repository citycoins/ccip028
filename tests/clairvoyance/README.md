# Clairvoyance checks

14 statements that [Clairvoyance](https://github.com/jcnelson/clairvoyance) proves about the three contracts. Each one lists every way in
which a function can end: what it returns, when, and every variable that it writes. If the contract does anything else, the check fails.

| File | What is proved |
|---|---|
| [`dev-pay.clar`](dev-pay.clar) (4) | only a developer's current address proposes a new one, only the proposed one confirms, and the other developer's half stays as it is |
| [`book.clar`](book.clar) (1) | only the DAO or its extensions change the smallest deposit, and only to more than 0 |
| [`vault.clar`](vault.clar) (9) | only the DAO or its extensions change a setting, only within its limit, and no other setting changes with it |

```bash
CLAIRVOYANCE=/path/to/clairvoyance bash tests/clairvoyance/run.sh
```

Tested with Clairvoyance `5a970c1`. That commit lacks `clairvoyance/src/sym/command.clar`, which it needs to build. An empty file will do,
since nothing uses it.

`build.py` appends each file to a copy of its contract, because Clairvoyance reads the statements from comments there. The contracts that
ours call are the mocks of the other tests. The DAO's answer to `is-extension` is left open, so the statements hold for any answer.

## What this doesn't cover

- **Everything that moves MIA, STX or sBTC, and `update-par`.** Clairvoyance doesn't know `as-contract?`, `get-stacks-block-info?` and
  `stx-account` yet, and stops there. The [Lean proofs](../../proofs/README.md) say what they cover of these.
- **`set-paused`.** It ends in `(and (not pause) … (var-set closes-at …))`, and Clairvoyance takes that write as always done. A check of it
  would pass with a false statement.
- **More than one call.** Each statement is about a single call, from any state.
- **Overflow.** Clairvoyance leaves out sums that are too large and subtractions below 0, where the VM aborts. The functions checked here
  do neither.
- **A wrong tag.** Clairvoyance ignores a comment that doesn't start with exactly `#[clairvoyance(` and still says "checks passed". So
  `run.sh` first makes sure that it refuses a false statement.
