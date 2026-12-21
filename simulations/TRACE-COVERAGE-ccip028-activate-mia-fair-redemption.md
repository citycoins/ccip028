# Trace coverage: ccip028-activate-mia-fair-redemption

From `simulations/trace-coverage.mjs` on 2026-12-21, source at contracts/proposals/ccip028-activate-mia-fair-redemption.clar (sha256 `a6adb9a7e7fd…`): 26 simulations, 1085 transactions (43 without a trace), every evaluated expression read from the stxer debug traces.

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
| `00d661fb` | 6 | 0 | 0 |
| `0164d4ec` | 15 | 0 | 68 |
| `0c2915b9` | 11 | 68 | 68 |
| `1c2b57b2` | 21 | 68 | 68 |
| `2401338b` | 15 | 68 | 68 |
| `46b1acd1` | 73 | 68 | 68 |
| `494d006f` | 11 | 68 | 68 |
| `534ab9d9` | 150 | 68 | 68 |
| `5760df30` | 19 | 68 | 68 |
| `69b75edd` | 213 | 68 | 68 |
| `7bb6e240` | 22 | 68 | 68 |
| `8012ddc0` | 15 | 68 | 68 |
| `9551781c` | 49 | 68 | 68 |
| `98435f05` | 29 | 68 | 68 |
| `99ca5634` | 48 | 68 | 68 |
| `9aacd884` | 31 | 68 | 68 |
| `a55926a3` | 28 | 68 | 70 |
| `a71f96e3` | 49 | 70 | 70 |
| `af5b69e9` | 74 | 70 | 70 |
| `b0581bf7` | 26 | 70 | 70 |
| `bf75dc08` | 78 | 70 | 70 |
| `bf75fb1e` | 15 | 70 | 70 |
| `d5c307c5` | 11 | 70 | 70 |
| `f590af8d` | 34 | 70 | 70 |
| `fc703ac5` | 22 | 70 | 70 |
| `ff7f4ad3` | 20 | 70 | 70 |

## Provenance and trace diagnostics

source contracts/proposals/ccip028-activate-mia-fair-redemption.clar at d038b62, sha256 `a6adb9a7e7fda118d2e9e558b3345a5afae524c5755109409ecd3286686e2377`. Only deployments with that exact code are counted.

| item | count |
|---|---|
| transactions | 1085 |
| no trace returned by stxer | 43 |
| trace decode errors | 0 |
| calls to a counted market instance | 18 |
| ... of which without a trace | 0 |
| ... of which decode errors | 0 |

| sim | counted instances |
|---|---|
| `00d661fb` | none |
| `0164d4ec` | ccip028-activate-mia-fair-redemption |
| `0c2915b9` | ccip028-activate-mia-fair-redemption |
| `1c2b57b2` | ccip028-activate-mia-fair-redemption |
| `2401338b` | none |
| `46b1acd1` | ccip028-activate-mia-fair-redemption |
| `494d006f` | ccip028-activate-mia-fair-redemption |
| `534ab9d9` | none |
| `5760df30` | ccip028-activate-mia-fair-redemption |
| `69b75edd` | ccip028-activate-mia-fair-redemption |
| `7bb6e240` | none |
| `8012ddc0` | ccip028-activate-mia-fair-redemption |
| `9551781c` | none |
| `98435f05` | none |
| `99ca5634` | ccip028-activate-mia-fair-redemption |
| `9aacd884` | none |
| `a55926a3` | ccip028-activate-mia-fair-redemption |
| `a71f96e3` | none |
| `af5b69e9` | none |
| `b0581bf7` | none |
| `bf75dc08` | ccip028-activate-mia-fair-redemption |
| `bf75fb1e` | ccip028-activate-mia-fair-redemption |
| `d5c307c5` | ccip028-activate-mia-fair-redemption |
| `f590af8d` | none |
| `fc703ac5` | ccip028-activate-mia-fair-redemption |
| `ff7f4ad3` | ccip028-activate-mia-fair-redemption |

| excluded deployment (name@hash) | sims |
|---|---|
| ccd015-dev-pay-mia@bf7bd7f6cbfd | 13 |
| ccd015-redemption-book-mia-stx@66bc78fe4d06 | 25 |
| ccd015-redemption-book-mia-stx@ad3ed5578337 | 1 |
| ccd016-swap-vault-mia-v2@5fea62878567 | 1 |
| ccd016-swap-vault-mia-v2@c300ab4a5839 | 24 |
| ccip-ccd016-dia-band-restore@b64ffa43801f | 1 |
| ccip027-ccd016-dia-band-off@0c6f63f09035 | 1 |
| old-redemption-book@dc2ac4db703d | 1 |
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
| sim-neg-v-1@e0750f20428e | 1 |
| sim-neg-v-2@d0d31323efee | 1 |
| sim-neg-v-3@240f22cbdcd2 | 1 |
| sim-neg-v-4@db813ccb2f73 | 1 |
| sim-neg-v-5@6db99ef42c44 | 1 |
| sim-neg-v-6@0a88a1082ea4 | 1 |
| sim-neg-v-7@72c0126a0fc1 | 1 |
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
