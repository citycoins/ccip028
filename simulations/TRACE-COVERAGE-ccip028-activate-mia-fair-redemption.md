# Trace coverage: ccip028-activate-mia-fair-redemption

From `simulations/trace-coverage.mjs` on 2026-12-21, source at contracts/proposals/ccip028-activate-mia-fair-redemption.clar at aac722a: 26 simulations, 1088 transactions (44 without a trace), every evaluated expression read from the stxer debug traces.

The 26 simulations are the stxer forks of the 23 runs in [README-ccip028-simulations.md](README-ccip028-simulations.md) (ids from the tracked `results/`). A sim counts only where it deployed the exact pinned bytes. The forks start after Bitcoin block 979,500 (Epoch 4.1), so the sources ran as Clarity 7. The regenerate command writes the tool output only, without this paragraph:

```sh
IDS=$(git ls-files simulations/results | xargs grep -hoE 'mainnet/[0-9a-f]{32}' | sed 's#.*/##' | sort -u | paste -sd,)
node simulations/trace-coverage.mjs --source contracts/proposals/ccip028-activate-mia-fair-redemption.clar --contract ccip028-activate-mia-fair-redemption --clarity 7 --by-source --md --sims $IDS \
  > simulations/TRACE-COVERAGE-ccip028-activate-mia-fair-redemption.md
```

| metric | value |
|---|---|
| expressions executed / total | 41 / 48 (85.4%) |
| code lines touched / total | 32 / 36 (88.9%) |
| function body lines touched / total (top-level definitions excluded) | 32 / 32 (100.0%) |
| branch nodes (if / match / asserts! / try! / unwrap! family; guard arms = pass and fail) | 17: 2 full, 15 partial, 0 never reached |

## Branches with one arm never taken (15)

| line | function | kind | state |
|---|---|---|---|
| 26 | execute | try! | one arm (pass only, fail never) |
| 32 | execute | try! | one arm (pass only, fail never) |
| 36 | execute | try! | one arm (pass only, fail never) |
| 43 | execute | try! | one arm (pass only, fail never) |
| 44 | execute | try! | one arm (pass only, fail never) |
| 45 | execute | try! | one arm (pass only, fail never) |
| 46 | execute | try! | one arm (pass only, fail never) |
| 47 | execute | try! | one arm (pass only, fail never) |
| 48 | execute | try! | one arm (pass only, fail never) |
| 49 | execute | try! | one arm (pass only, fail never) |
| 50 | execute | try! | one arm (pass only, fail never) |
| 51 | execute | try! | one arm (pass only, fail never) |
| 57 | execute | try! | one arm (pass only, fail never) |
| 58 | execute | try! | one arm (pass only, fail never) |
| 59 | execute | try! | one arm (pass only, fail never) |

## Branch nodes never reached (0)

| line | function | kind |
|---|---|---|

## Uncovered code lines by function

| function | lines |
|---|---|
| (top) | 5, 7, 8, 9 |

## Expressions not executed, by function

| function | expressions |
|---|---|
| (top) | 7 |

## Per simulation (cumulative executed expressions of ccip028-activate-mia-fair-redemption)

| sim | txs | before | after |
|---|---|---|---|
| `00c6d529` | 34 | 0 | 0 |
| `0af0775d` | 213 | 0 | 68 |
| `183ec6bb` | 19 | 68 | 68 |
| `19c6944b` | 51 | 68 | 68 |
| `22d025f1` | 6 | 68 | 68 |
| `2db2b2b4` | 49 | 68 | 68 |
| `412e6e7f` | 15 | 68 | 68 |
| `53cf991a` | 20 | 68 | 68 |
| `58192ad3` | 26 | 68 | 68 |
| `64f8f5df` | 74 | 68 | 68 |
| `74e47aec` | 21 | 68 | 68 |
| `97ce899f` | 11 | 68 | 68 |
| `9b7846ff` | 49 | 68 | 68 |
| `b2379af7` | 22 | 68 | 68 |
| `b69ddc97` | 15 | 68 | 68 |
| `bd78cd6e` | 15 | 68 | 68 |
| `bdfe530a` | 11 | 68 | 68 |
| `c2aae930` | 73 | 68 | 68 |
| `c832705b` | 29 | 68 | 68 |
| `c93a20f2` | 150 | 68 | 68 |
| `c99ed113` | 28 | 68 | 70 |
| `d59251a3` | 22 | 70 | 70 |
| `e16970d9` | 15 | 70 | 70 |
| `ecfb57d3` | 31 | 70 | 70 |
| `f0f4ca8e` | 78 | 70 | 70 |
| `fa72adfc` | 11 | 70 | 70 |

## Provenance and trace diagnostics

source contracts/proposals/ccip028-activate-mia-fair-redemption.clar at aac722a, sha256 `a6adb9a7e7fda118d2e9e558b3345a5afae524c5755109409ecd3286686e2377`. Only deployments with that exact code are counted.

| item | count |
|---|---|
| transactions | 1088 |
| no trace returned by stxer | 44 |
| trace decode errors | 0 |
| calls to a counted market instance | 18 |
| ... of which without a trace | 0 |
| ... of which decode errors | 0 |

| sim | counted instances |
|---|---|
| `00c6d529` | none |
| `0af0775d` | ccip028-activate-mia-fair-redemption |
| `183ec6bb` | ccip028-activate-mia-fair-redemption |
| `19c6944b` | ccip028-activate-mia-fair-redemption |
| `22d025f1` | none |
| `2db2b2b4` | none |
| `412e6e7f` | ccip028-activate-mia-fair-redemption |
| `53cf991a` | ccip028-activate-mia-fair-redemption |
| `58192ad3` | none |
| `64f8f5df` | none |
| `74e47aec` | ccip028-activate-mia-fair-redemption |
| `97ce899f` | ccip028-activate-mia-fair-redemption |
| `9b7846ff` | none |
| `b2379af7` | none |
| `b69ddc97` | none |
| `bd78cd6e` | ccip028-activate-mia-fair-redemption |
| `bdfe530a` | ccip028-activate-mia-fair-redemption |
| `c2aae930` | ccip028-activate-mia-fair-redemption |
| `c832705b` | none |
| `c93a20f2` | none |
| `c99ed113` | ccip028-activate-mia-fair-redemption |
| `d59251a3` | ccip028-activate-mia-fair-redemption |
| `e16970d9` | ccip028-activate-mia-fair-redemption |
| `ecfb57d3` | none |
| `f0f4ca8e` | ccip028-activate-mia-fair-redemption |
| `fa72adfc` | ccip028-activate-mia-fair-redemption |

| excluded deployment (name@hash) | sims |
|---|---|
| ccd015-dev-pay-mia@bf7bd7f6cbfd | 13 |
| ccd015-redemption-book-mia-stx@0eaeeaf6c4ab | 25 |
| ccd015-redemption-book-mia-stx@c0890d4bbee6 | 1 |
| ccd016-swap-vault-mia-v2@5fea62878567 | 1 |
| ccd016-swap-vault-mia-v2@c300ab4a5839 | 24 |
| ccip-ccd016-dia-band-restore@b64ffa43801f | 1 |
| ccip027-ccd016-dia-band-off@0c6f63f09035 | 1 |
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
