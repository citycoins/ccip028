# Trace coverage: ccd015-dev-pay-mia

From `simulations/trace-coverage.mjs` on 2026-12-21, source at contracts/extensions/ccd015-dev-pay-mia.clar (sha256 `bf7bd7f6cbfd…`): 26 simulations, 1085 transactions (43 without a trace), every evaluated expression read from the stxer debug traces.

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
| `00d661fb` | 6 | 0 | 0 |
| `0164d4ec` | 15 | 0 | 0 |
| `0c2915b9` | 11 | 0 | 0 |
| `1c2b57b2` | 21 | 0 | 0 |
| `2401338b` | 15 | 0 | 0 |
| `46b1acd1` | 73 | 0 | 0 |
| `494d006f` | 11 | 0 | 0 |
| `534ab9d9` | 150 | 0 | 0 |
| `5760df30` | 19 | 0 | 0 |
| `69b75edd` | 213 | 0 | 0 |
| `7bb6e240` | 22 | 0 | 0 |
| `8012ddc0` | 15 | 0 | 0 |
| `9551781c` | 49 | 0 | 0 |
| `98435f05` | 29 | 0 | 0 |
| `99ca5634` | 48 | 0 | 16 |
| `9aacd884` | 31 | 16 | 16 |
| `a55926a3` | 28 | 16 | 16 |
| `a71f96e3` | 49 | 16 | 16 |
| `af5b69e9` | 74 | 16 | 16 |
| `b0581bf7` | 26 | 16 | 16 |
| `bf75dc08` | 78 | 16 | 16 |
| `bf75fb1e` | 15 | 16 | 16 |
| `d5c307c5` | 11 | 16 | 16 |
| `f590af8d` | 34 | 16 | 16 |
| `fc703ac5` | 22 | 16 | 16 |
| `ff7f4ad3` | 20 | 16 | 16 |

## Provenance and trace diagnostics

source contracts/extensions/ccd015-dev-pay-mia.clar at the working tree, sha256 `bf7bd7f6cbfd43af4c0f30e89a68be8ba9910e427aacd0ae84af8d7aa401b396`. Only deployments with that exact code are counted.

| item | count |
|---|---|
| transactions | 1085 |
| no trace returned by stxer | 43 |
| trace decode errors | 0 |
| calls to a counted market instance | 15 |
| ... of which without a trace | 0 |
| ... of which decode errors | 0 |

| sim | counted instances |
|---|---|
| `00d661fb` | none |
| `0164d4ec` | ccd015-dev-pay-mia |
| `0c2915b9` | ccd015-dev-pay-mia |
| `1c2b57b2` | ccd015-dev-pay-mia |
| `2401338b` | none |
| `46b1acd1` | ccd015-dev-pay-mia |
| `494d006f` | ccd015-dev-pay-mia |
| `534ab9d9` | none |
| `5760df30` | ccd015-dev-pay-mia |
| `69b75edd` | ccd015-dev-pay-mia |
| `7bb6e240` | none |
| `8012ddc0` | ccd015-dev-pay-mia |
| `9551781c` | none |
| `98435f05` | none |
| `99ca5634` | ccd015-dev-pay-mia |
| `9aacd884` | none |
| `a55926a3` | none |
| `a71f96e3` | none |
| `af5b69e9` | none |
| `b0581bf7` | none |
| `bf75dc08` | none |
| `bf75fb1e` | ccd015-dev-pay-mia |
| `d5c307c5` | ccd015-dev-pay-mia |
| `f590af8d` | none |
| `fc703ac5` | ccd015-dev-pay-mia |
| `ff7f4ad3` | ccd015-dev-pay-mia |

| excluded deployment (name@hash) | sims |
|---|---|
| ccd015-redemption-book-mia-stx@66bc78fe4d06 | 25 |
| ccd015-redemption-book-mia-stx@ad3ed5578337 | 1 |
| ccd016-swap-vault-mia-v2@5fea62878567 | 1 |
| ccd016-swap-vault-mia-v2@c300ab4a5839 | 24 |
| ccip-ccd016-dia-band-restore@b64ffa43801f | 1 |
| ccip027-ccd016-dia-band-off@0c6f63f09035 | 1 |
| ccip028-activate-mia-fair-redemption@a6adb9a7e7fd | 15 |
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
