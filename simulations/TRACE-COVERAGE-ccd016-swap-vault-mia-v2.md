# Trace coverage: ccd016-swap-vault-mia-v2

From `simulations/trace-coverage.mjs` on 2026-12-21, source at contracts/extensions/ccd016-swap-vault-mia-v2.clar (sha256 `c300ab4a5839…`): 26 simulations, 1085 transactions (43 without a trace), every evaluated expression read from the stxer debug traces.

The 26 simulations are the stxer forks of the 23 runs in [README-ccip028-simulations.md](README-ccip028-simulations.md) (ids from the tracked `results/`). A sim counts only where it deployed the exact pinned bytes. The forks start after Bitcoin block 979,500 (Epoch 4.1), so the sources ran as Clarity 7. The regenerate command writes the tool output only, without this paragraph:

```sh
IDS=$(git ls-files simulations/results | xargs grep -hoE 'mainnet/[0-9a-f]{32}' | sed 's#.*/##' | sort -u | paste -sd,)
node simulations/trace-coverage.mjs --source contracts/extensions/ccd016-swap-vault-mia-v2.clar --contract ccd016-swap-vault-mia-v2 --clarity 7 --by-source --md --sims $IDS \
  > simulations/TRACE-COVERAGE-ccd016-swap-vault-mia-v2.md
```

| metric | value |
|---|---|
| expressions executed / total | 627 / 757 (82.8%) |
| code lines touched / total | 492 / 550 (89.5%) |
| function body lines touched / total (top-level definitions excluded) | 492 / 492 (100.0%) |
| branch nodes (if / match / asserts! / try! / unwrap! family; guard arms = pass and fail) | 119: 83 full, 36 partial, 0 never reached |

## Branches with one arm never taken (36)

| line | function | kind | state |
|---|---|---|---|
| 268 | dao-recall-sbtc | unwrap-panic | one arm (pass only, fail never) |
| 271 | dao-recall-sbtc | try! | one arm (pass only, fail never) |
| 272 | dao-recall-sbtc | try! | one arm (pass only, fail never) |
| 286 | dao-reclaim | try! | one arm (pass only, fail never) |
| 298 | fund-from-treasury | unwrap! | one arm (pass only, fail never) |
| 399 | fuel-fair-book | try! | one arm (pass only, fail never) |
| 400 | fuel-fair-book | try! | one arm (pass only, fail never) |
| 429 | jing-place | try! | one arm (pass only, fail never) |
| 457 | jing-refloor | try! | one arm (pass only, fail never) |
| 458 | jing-refloor | try! | one arm (pass only, fail never) |
| 488 | jing-take | try! | one arm (pass only, fail never) |
| 540 | router-swap | try! | one arm (pass only, fail never) |
| 548 | router-swap | try! | one arm (pass only, fail never) |
| 556 | router-swap | asserts! | one arm (pass only, fail never) |
| 613 | router-swap-split | try! | one arm (pass only, fail never) |
| 624 | router-swap-split | try! | one arm (pass only, fail never) |
| 648 | router-swap-split | asserts! | one arm (pass only, fail never) |
| 704 | router-swap-split-dia | try! | one arm (pass only, fail never) |
| 717 | router-swap-split-dia | asserts! | one arm (pass only, fail never) |
| 807 | get-status | unwrap-panic | one arm (pass only, fail never) |
| 854 | get-no-pyth-price | asserts! | one arm (pass only, fail never) |
| 863 | get-no-pyth-price | try! | one arm (pass only, fail never) |
| 882 | get-dia-value | unwrap! | one arm (pass only, fail never) |
| 889 | get-dia-value | unwrap! | one arm (pass only, fail never) |
| 906 | get-dia-price | try! | one arm (pass only, fail never) |
| 909 | get-dia-price | asserts! | one arm (pass only, fail never) |
| 967 | sweep | try! | one arm (pass only, fail never) |
| 968 | sweep | try! | one arm (pass only, fail never) |
| 975 | sweep | try! | one arm (pass only, fail never) |
| 976 | sweep | try! | one arm (pass only, fail never) |
| 991 | sbtc-balance | unwrap-panic | one arm (pass only, fail never) |
| 1013 | current-mid | asserts! | one arm (pass only, fail never) |
| 1015 | current-mid | try! | one arm (pass only, fail never) |
| 1016 | current-mid | asserts! | one arm (pass only, fail never) |
| 1104 | reclaim-core | try! | one arm (pass only, fail never) |
| 1105 | reclaim-core | try! | one arm (pass only, fail never) |

## Branch nodes never reached (0)

| line | function | kind |
|---|---|---|

## Uncovered code lines by function

| function | lines |
|---|---|
| (top) | 35, 40, 41, 42, 43, 44, 45, 46, 47, 48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 58, 66, 68, 69, 72, 74, 76, 77, 78, 80, 81, 84, 89, 93, 94, 95, 96, 99, 100, 101, 102, 103, 105, 107, 109, 113, 115, 122, 123, 126, 130, 133, 135, 137, 140, 142, 146, 147, 151 |

## Expressions not executed, by function

| function | expressions |
|---|---|
| (top) | 130 |

## Per simulation (cumulative executed expressions of ccd016-swap-vault-mia-v2)

| sim | txs | before | after |
|---|---|---|---|
| `00d661fb` | 6 | 0 | 0 |
| `0164d4ec` | 15 | 0 | 215 |
| `0c2915b9` | 11 | 215 | 215 |
| `1c2b57b2` | 21 | 215 | 215 |
| `2401338b` | 15 | 215 | 482 |
| `46b1acd1` | 73 | 482 | 482 |
| `494d006f` | 11 | 482 | 568 |
| `534ab9d9` | 150 | 568 | 666 |
| `5760df30` | 19 | 666 | 694 |
| `69b75edd` | 213 | 694 | 694 |
| `7bb6e240` | 22 | 694 | 831 |
| `8012ddc0` | 15 | 831 | 862 |
| `9551781c` | 49 | 862 | 885 |
| `98435f05` | 29 | 885 | 885 |
| `99ca5634` | 48 | 885 | 885 |
| `9aacd884` | 31 | 885 | 893 |
| `a55926a3` | 28 | 893 | 893 |
| `a71f96e3` | 49 | 893 | 902 |
| `af5b69e9` | 74 | 902 | 1052 |
| `b0581bf7` | 26 | 1052 | 1071 |
| `bf75dc08` | 78 | 1071 | 1078 |
| `bf75fb1e` | 15 | 1078 | 1078 |
| `d5c307c5` | 11 | 1078 | 1078 |
| `f590af8d` | 34 | 1078 | 1079 |
| `fc703ac5` | 22 | 1079 | 1120 |
| `ff7f4ad3` | 20 | 1120 | 1120 |

## Provenance and trace diagnostics

source contracts/extensions/ccd016-swap-vault-mia-v2.clar at be68f7d, sha256 `c300ab4a58395cb9564aaaa7c4388314154684d7c00a1b353a7dd23534074601`. Only deployments with that exact code are counted.

| item | count |
|---|---|
| transactions | 1085 |
| no trace returned by stxer | 43 |
| trace decode errors | 0 |
| calls to a counted market instance | 177 |
| ... of which without a trace | 0 |
| ... of which decode errors | 0 |

| sim | counted instances |
|---|---|
| `00d661fb` | none |
| `0164d4ec` | ccd016-swap-vault-mia-v2 |
| `0c2915b9` | ccd016-swap-vault-mia-v2 |
| `1c2b57b2` | ccd016-swap-vault-mia-v2 |
| `2401338b` | ccd016-swap-vault-mia-v2 |
| `46b1acd1` | ccd016-swap-vault-mia-v2 |
| `494d006f` | ccd016-swap-vault-mia-v2 |
| `534ab9d9` | ccd016-swap-vault-mia-v2 |
| `5760df30` | ccd016-swap-vault-mia-v2 |
| `69b75edd` | ccd016-swap-vault-mia-v2 |
| `7bb6e240` | ccd016-swap-vault-mia-v2 |
| `8012ddc0` | ccd016-swap-vault-mia-v2 |
| `9551781c` | ccd016-swap-vault-mia-v2 |
| `98435f05` | none |
| `99ca5634` | ccd016-swap-vault-mia-v2 |
| `9aacd884` | ccd016-swap-vault-mia-v2 |
| `a55926a3` | ccd016-swap-vault-mia-v2 |
| `a71f96e3` | ccd016-swap-vault-mia-v2 |
| `af5b69e9` | ccd016-swap-vault-mia-v2 |
| `b0581bf7` | ccd016-swap-vault-mia-v2 |
| `bf75dc08` | ccd016-swap-vault-mia-v2 |
| `bf75fb1e` | ccd016-swap-vault-mia-v2 |
| `d5c307c5` | ccd016-swap-vault-mia-v2 |
| `f590af8d` | ccd016-swap-vault-mia-v2 |
| `fc703ac5` | ccd016-swap-vault-mia-v2 |
| `ff7f4ad3` | ccd016-swap-vault-mia-v2 |

| excluded deployment (name@hash) | sims |
|---|---|
| ccd015-dev-pay-mia@bf7bd7f6cbfd | 13 |
| ccd015-redemption-book-mia-stx@66bc78fe4d06 | 25 |
| ccd015-redemption-book-mia-stx@ad3ed5578337 | 1 |
| ccd016-swap-vault-mia-v2@5fea62878567 | 1 |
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
