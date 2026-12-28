# Trace coverage: ccd015-dev-pay-mia

From `simulations/trace-coverage.mjs` on 2026-12-21, source at contracts/extensions/ccd015-dev-pay-mia.clar at aac722a: 26 simulations, 1088 transactions (44 without a trace), every evaluated expression read from the stxer debug traces.

The 26 simulations are the stxer forks of the 23 runs in [README-ccip028-simulations.md](README-ccip028-simulations.md) (ids from the tracked `results/`). A sim counts only where it deployed the exact pinned bytes. The forks start after Bitcoin block 979,500 (Epoch 4.1), so the sources ran as Clarity 7. The forks stop before the vesting block (1,006,600), so they reach `pay-devs` only for its refusal (`u15016`) and the book's transfers into this contract; the payout, the split and the empty-balance refusal (`u15017`) are covered in simnet (`tests/book/book.test.ts`, 100% book coverage gate) and by the fuzz invariant on developer pay. The regenerate command writes the tool output only, without this paragraph:

```sh
IDS=$(git ls-files simulations/results | xargs grep -hoE 'mainnet/[0-9a-f]{32}' | sed 's#.*/##' | sort -u | paste -sd,)
node simulations/trace-coverage.mjs --source contracts/extensions/ccd015-dev-pay-mia.clar --contract ccd015-dev-pay-mia --clarity 7 --by-source --md --sims $IDS \
  > simulations/TRACE-COVERAGE-ccd015-dev-pay-mia.md
```

| metric | value |
|---|---|
| expressions executed / total | 7 / 34 (20.6%) |
| code lines touched / total | 6 / 27 (22.2%) |
| function body lines touched / total (top-level definitions excluded) | 6 / 20 (30.0%) |
| branch nodes (if / match / asserts! / try! / unwrap! family; guard arms = pass and fail) | 7: 0 full, 2 partial, 5 never reached |

## Branches with one arm never taken (2)

| line | function | kind | state |
|---|---|---|---|
| 27 | pay-devs | unwrap! | one arm (pass only, fail never) |
| 33 | pay-devs | asserts! | one arm (fail only, pass never) |

## Branch nodes never reached (5)

| line | function | kind |
|---|---|---|
| 35 | pay-devs | asserts! |
| 36 | pay-devs | try! |
| 37 | pay-devs | try! |
| 38 | pay-devs | try! |
| 56 | get-info | unwrap-panic |

## Uncovered code lines by function

| function | lines |
|---|---|
| pay-devs | 35, 36, 37, 38, 39, 42, 43, 44, 45, 46 |
| (top) | 11, 14, 15, 18, 20, 21, 22 |
| get-info | 54, 56, 57, 59 |

## Expressions not executed, by function

| function | expressions |
|---|---|
| (top) | 12 |
| pay-devs | 12 |
| get-info | 3 |

## Per simulation (cumulative executed expressions of ccd015-dev-pay-mia)

| sim | txs | before | after |
|---|---|---|---|
| `00c6d529` | 34 | 0 | 0 |
| `0af0775d` | 213 | 0 | 0 |
| `183ec6bb` | 19 | 0 | 0 |
| `19c6944b` | 51 | 0 | 16 |
| `22d025f1` | 6 | 16 | 16 |
| `2db2b2b4` | 49 | 16 | 16 |
| `412e6e7f` | 15 | 16 | 16 |
| `53cf991a` | 20 | 16 | 16 |
| `58192ad3` | 26 | 16 | 16 |
| `64f8f5df` | 74 | 16 | 16 |
| `74e47aec` | 21 | 16 | 16 |
| `97ce899f` | 11 | 16 | 16 |
| `9b7846ff` | 49 | 16 | 16 |
| `b2379af7` | 22 | 16 | 16 |
| `b69ddc97` | 15 | 16 | 16 |
| `bd78cd6e` | 15 | 16 | 16 |
| `bdfe530a` | 11 | 16 | 16 |
| `c2aae930` | 73 | 16 | 16 |
| `c832705b` | 29 | 16 | 16 |
| `c93a20f2` | 150 | 16 | 16 |
| `c99ed113` | 28 | 16 | 16 |
| `d59251a3` | 22 | 16 | 16 |
| `e16970d9` | 15 | 16 | 16 |
| `ecfb57d3` | 31 | 16 | 16 |
| `f0f4ca8e` | 78 | 16 | 16 |
| `fa72adfc` | 11 | 16 | 16 |

## Provenance and trace diagnostics

source contracts/extensions/ccd015-dev-pay-mia.clar at aac722a, sha256 `bf7bd7f6cbfd43af4c0f30e89a68be8ba9910e427aacd0ae84af8d7aa401b396`. Only deployments with that exact code are counted.

| item | count |
|---|---|
| transactions | 1088 |
| no trace returned by stxer | 44 |
| trace decode errors | 0 |
| calls to a counted market instance | 15 |
| ... of which without a trace | 0 |
| ... of which decode errors | 0 |

| sim | counted instances |
|---|---|
| `00c6d529` | none |
| `0af0775d` | ccd015-dev-pay-mia |
| `183ec6bb` | ccd015-dev-pay-mia |
| `19c6944b` | ccd015-dev-pay-mia |
| `22d025f1` | none |
| `2db2b2b4` | none |
| `412e6e7f` | ccd015-dev-pay-mia |
| `53cf991a` | ccd015-dev-pay-mia |
| `58192ad3` | none |
| `64f8f5df` | none |
| `74e47aec` | ccd015-dev-pay-mia |
| `97ce899f` | ccd015-dev-pay-mia |
| `9b7846ff` | none |
| `b2379af7` | none |
| `b69ddc97` | none |
| `bd78cd6e` | ccd015-dev-pay-mia |
| `bdfe530a` | ccd015-dev-pay-mia |
| `c2aae930` | ccd015-dev-pay-mia |
| `c832705b` | none |
| `c93a20f2` | none |
| `c99ed113` | none |
| `d59251a3` | ccd015-dev-pay-mia |
| `e16970d9` | ccd015-dev-pay-mia |
| `ecfb57d3` | none |
| `f0f4ca8e` | none |
| `fa72adfc` | ccd015-dev-pay-mia |

| excluded deployment (name@hash) | sims |
|---|---|
| ccd015-redemption-book-mia-stx@0eaeeaf6c4ab | 25 |
| ccd015-redemption-book-mia-stx@c0890d4bbee6 | 1 |
| ccd016-swap-vault-mia-v2@5fea62878567 | 1 |
| ccd016-swap-vault-mia-v2@c300ab4a5839 | 24 |
| ccip-ccd016-dia-band-restore@b64ffa43801f | 1 |
| ccip027-ccd016-dia-band-off@0c6f63f09035 | 1 |
| ccip028-activate-mia-fair-redemption@a6adb9a7e7fd | 15 |
| old-redemption-book@fedae9bdf7f3 | 1 |
| sim-bait-move@ce84a9759271 | 1 |
| sim-ccd015-update-par@1c5bb282b8ff | 1 |
| sim-dao-proxy@160bef279362 | 1 |
| sim-dao-proxy@1cc88a8bee4f | 1 |
| sim-dao-proxy@2efc1a6f5b1a | 1 |
| sim-dao-proxy@b2e163b1f4a0 | 1 |
| sim-dao-proxy@b2feebef6685 | 1 |
| sim-dao-proxy@b5060b6ab25a | 1 |
| sim-dao-proxy@d18facde311a | 1 |
| sim-dao-proxy@e23dd667a8d3 | 1 |
| sim-emergency-dao-proxy@e0a690594abf | 2 |
| sim-neg-b-min-200k@7cd2a98aedfc | 1 |
| sim-neg-b-par-first@1c5bb282b8ff | 1 |
| sim-neg-v-1@ae6b050e9196 | 1 |
| sim-neg-v-2@369c712c363a | 1 |
| sim-neg-v-3@085a77556e93 | 1 |
| sim-neg-v-4@ca2252307436 | 1 |
| sim-neg-v-5@262d82a6f4f5 | 1 |
| sim-neg-v-6@dd4a8d6f53c6 | 1 |
| sim-neg-v-7@4186ab60472e | 1 |
| sim-neg-v-band-1@1cb6b8835b4f | 1 |
| sim-neg-v-dia-split@c568d1d37685 | 1 |
| sim-neg-v-recall-empty@bded9a96b1b4 | 1 |
| sim-neg-v-slippage-0@528a4e94970d | 1 |
| sim-neg-v-spread-51@cec8a8bebf8c | 1 |
| sim-neg-v-trim-500@68a6675e9d8f | 1 |
| sim-stx-send@ee7fd5652ae8 | 6 |
| test-open-old-book@3c681f0759cd | 1 |
| test-pool-recall-stx@70d483226f01 | 1 |
| test-recall-fixed@b139bb0e9554 | 1 |
| test-recall-plain@a4316bf7d4a0 | 1 |
| test-recall-stx-empty@70d483226f01 | 1 |
| test-recall-stx@70d483226f01 | 1 |
| test-sweep-empty@a524fda62337 | 1 |
| test-sweep@a524fda62337 | 1 |
