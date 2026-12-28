# Trace coverage: ccd016-swap-vault-mia-v2

From `simulations/trace-coverage.mjs` on 2026-12-21, source at contracts/extensions/ccd016-swap-vault-mia-v2.clar at be68f7d: 26 simulations, 1088 transactions (44 without a trace), every evaluated expression read from the stxer debug traces.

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
| 1019 | current-mid | asserts! | one arm (pass only, fail never) |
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
| `00c6d529` | 34 | 0 | 401 |
| `0af0775d` | 213 | 401 | 477 |
| `183ec6bb` | 19 | 477 | 505 |
| `19c6944b` | 51 | 505 | 505 |
| `22d025f1` | 6 | 505 | 505 |
| `2db2b2b4` | 49 | 505 | 595 |
| `412e6e7f` | 15 | 595 | 595 |
| `53cf991a` | 20 | 595 | 655 |
| `58192ad3` | 26 | 655 | 794 |
| `64f8f5df` | 74 | 794 | 1028 |
| `74e47aec` | 21 | 1028 | 1028 |
| `97ce899f` | 11 | 1028 | 1028 |
| `9b7846ff` | 49 | 1028 | 1047 |
| `b2379af7` | 22 | 1047 | 1067 |
| `b69ddc97` | 15 | 1067 | 1068 |
| `bd78cd6e` | 15 | 1068 | 1068 |
| `bdfe530a` | 11 | 1068 | 1068 |
| `c2aae930` | 73 | 1068 | 1068 |
| `c832705b` | 29 | 1068 | 1068 |
| `c93a20f2` | 150 | 1068 | 1072 |
| `c99ed113` | 28 | 1072 | 1072 |
| `d59251a3` | 22 | 1072 | 1113 |
| `e16970d9` | 15 | 1113 | 1113 |
| `ecfb57d3` | 31 | 1113 | 1113 |
| `f0f4ca8e` | 78 | 1113 | 1120 |
| `fa72adfc` | 11 | 1120 | 1120 |

## Provenance and trace diagnostics

source contracts/extensions/ccd016-swap-vault-mia-v2.clar at be68f7d, sha256 `c300ab4a58395cb9564aaaa7c4388314154684d7c00a1b353a7dd23534074601`. Only deployments with that exact code are counted.

| item | count |
|---|---|
| transactions | 1088 |
| no trace returned by stxer | 44 |
| trace decode errors | 0 |
| calls to a counted market instance | 177 |
| ... of which without a trace | 0 |
| ... of which decode errors | 0 |

| sim | counted instances |
|---|---|
| `00c6d529` | ccd016-swap-vault-mia-v2 |
| `0af0775d` | ccd016-swap-vault-mia-v2 |
| `183ec6bb` | ccd016-swap-vault-mia-v2 |
| `19c6944b` | ccd016-swap-vault-mia-v2 |
| `22d025f1` | none |
| `2db2b2b4` | ccd016-swap-vault-mia-v2 |
| `412e6e7f` | ccd016-swap-vault-mia-v2 |
| `53cf991a` | ccd016-swap-vault-mia-v2 |
| `58192ad3` | ccd016-swap-vault-mia-v2 |
| `64f8f5df` | ccd016-swap-vault-mia-v2 |
| `74e47aec` | ccd016-swap-vault-mia-v2 |
| `97ce899f` | ccd016-swap-vault-mia-v2 |
| `9b7846ff` | ccd016-swap-vault-mia-v2 |
| `b2379af7` | ccd016-swap-vault-mia-v2 |
| `b69ddc97` | ccd016-swap-vault-mia-v2 |
| `bd78cd6e` | ccd016-swap-vault-mia-v2 |
| `bdfe530a` | ccd016-swap-vault-mia-v2 |
| `c2aae930` | ccd016-swap-vault-mia-v2 |
| `c832705b` | none |
| `c93a20f2` | ccd016-swap-vault-mia-v2 |
| `c99ed113` | ccd016-swap-vault-mia-v2 |
| `d59251a3` | ccd016-swap-vault-mia-v2 |
| `e16970d9` | ccd016-swap-vault-mia-v2 |
| `ecfb57d3` | ccd016-swap-vault-mia-v2 |
| `f0f4ca8e` | ccd016-swap-vault-mia-v2 |
| `fa72adfc` | ccd016-swap-vault-mia-v2 |

| excluded deployment (name@hash) | sims |
|---|---|
| ccd015-dev-pay-mia@bf7bd7f6cbfd | 13 |
| ccd015-redemption-book-mia-stx@0eaeeaf6c4ab | 25 |
| ccd015-redemption-book-mia-stx@c0890d4bbee6 | 1 |
| ccd016-swap-vault-mia-v2@5fea62878567 | 1 |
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
