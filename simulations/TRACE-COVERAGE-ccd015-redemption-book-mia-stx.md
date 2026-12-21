# Trace coverage: ccd015-redemption-book-mia-stx

From `simulations/trace-coverage.mjs` on 2026-12-21, source at contracts/extensions/ccd015-redemption-book-mia-stx.clar (sha256 `66bc78fe4d06…`): 26 simulations, 1085 transactions (43 without a trace), every evaluated expression read from the stxer debug traces.

The 26 simulations are the stxer forks of the 23 runs in [README-ccip028-simulations.md](README-ccip028-simulations.md) (ids from the tracked `results/`). A sim counts only where it deployed the exact pinned bytes. The forks start after Bitcoin block 979,500 (Epoch 4.1), so the sources ran as Clarity 7. The regenerate command writes the tool output only, without this paragraph:

```sh
IDS=$(git ls-files simulations/results | xargs grep -hoE 'mainnet/[0-9a-f]{32}' | sed 's#.*/##' | sort -u | paste -sd,)
node simulations/trace-coverage.mjs --source contracts/extensions/ccd015-redemption-book-mia-stx.clar --contract ccd015-redemption-book-mia-stx --clarity 7 --by-source --md --sims $IDS \
  > simulations/TRACE-COVERAGE-ccd015-redemption-book-mia-stx.md
```

| metric | value |
|---|---|
| expressions executed / total | 568 / 738 (77.0%) |
| code lines touched / total | 416 / 531 (78.3%) |
| function body lines touched / total (top-level definitions excluded) | 416 / 455 (91.4%) |
| branch nodes (if / match / asserts! / try! / unwrap! family; guard arms = pass and fail) | 75: 40 full, 31 partial, 4 never reached |

## Branches with one arm never taken (31)

| line | function | kind | state |
|---|---|---|---|
| 232 | dao-recall-stx | try! | one arm (pass only, fail never) |
| 233 | dao-recall-stx | try! | one arm (pass only, fail never) |
| 248 | set-min-deposit | asserts! | one arm (pass only, fail never) |
| 260 | update-par | unwrap! | one arm (pass only, fail never) |
| 263 | update-par | asserts! | one arm (pass only, fail never) |
| 295 | deposit | asserts! | one arm (pass only, fail never) |
| 296 | deposit | asserts! | one arm (pass only, fail never) |
| 302 | deposit | try! | one arm (pass only, fail never) |
| 332 | withdraw | asserts! | one arm (pass only, fail never) |
| 334 | withdraw | try! | one arm (pass only, fail never) |
| 339 | withdraw | asserts! | one arm (pass only, fail never) |
| 341 | withdraw | try! | one arm (pass only, fail never) |
| 342 | withdraw | try! | one arm (pass only, fail never) |
| 368 | move | asserts! | one arm (pass only, fail never) |
| 369 | move | asserts! | one arm (pass only, fail never) |
| 371 | move | try! | one arm (pass only, fail never) |
| 375 | move | asserts! | one arm (pass only, fail never) |
| 376 | move | asserts! | one arm (pass only, fail never) |
| 422 | claim-one | try! | one arm (pass only, fail never) |
| 447 | clear | asserts! | one arm (pass only, fail never) |
| 448 | clear | asserts! | one arm (pass only, fail never) |
| 478 | clear | try! | one arm (pass only, fail never) |
| 479 | clear | try! | one arm (pass only, fail never) |
| 609 | calculate-par | if | one arm (else only) |
| 635 | get-mia-total-supply | unwrap-panic | one arm (pass only, fail never) |
| 639 | get-mia-total-supply | unwrap-panic | one arm (pass only, fail never) |
| 672 | claim-step | match | one arm (then only) |
| 703 | price-at | if | one arm (then only) |
| 766 | compounded | if | one arm (then only) |
| 808 | settle | try! | one arm (pass only, fail never) |
| 809 | settle | try! | one arm (pass only, fail never) |

## Branch nodes never reached (4)

| line | function | kind |
|---|---|---|
| 487 | clear | try! |
| 488 | clear | try! |
| 574 | get-position | match |
| 594 | preview-clear | match |

## Uncovered code lines by function

| function | lines |
|---|---|
| (top) | 40, 45, 46, 47, 48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 59, 60, 62, 66, 69, 71, 75, 80, 83, 84, 85, 87, 88, 89, 90, 93, 94, 97, 98, 99, 100, 101, 102, 103, 104, 108, 109, 111, 118, 119, 123, 124, 126, 129, 130, 134, 136, 137, 144, 145, 146, 147, 148, 149, 150, 151, 152, 157, 158, 159, 160, 161, 163, 167, 168, 169, 170, 171, 172, 173, 174, 175 |
| get-info | 646, 647, 648, 649, 650, 652, 653, 654, 655, 656, 657, 658, 659, 660, 662 |
| preview-clear | 586, 587, 588, 590, 591, 592, 593, 594, 595, 596 |
| get-position | 574, 575, 576, 577, 578, 580 |
| clear | 487, 488 |
| get-pool | 562, 563 |
| callback | 197 |
| get-par-ustx | 528 |
| get-par-ustx-per-1m-mia | 533 |
| get-pools | 569 |

## Expressions not executed, by function

| function | expressions |
|---|---|
| (top) | 117 |
| get-info | 18 |
| get-position | 9 |
| preview-clear | 9 |
| get-pool | 5 |
| clear | 4 |
| get-par-ustx | 3 |
| get-par-ustx-per-1m-mia | 3 |
| callback | 1 |
| get-pools | 1 |

## Per simulation (cumulative executed expressions of ccd015-redemption-book-mia-stx)

| sim | txs | before | after |
|---|---|---|---|
| `00d661fb` | 6 | 0 | 80 |
| `0164d4ec` | 15 | 80 | 125 |
| `0c2915b9` | 11 | 125 | 125 |
| `1c2b57b2` | 21 | 125 | 161 |
| `2401338b` | 15 | 161 | 161 |
| `46b1acd1` | 73 | 161 | 860 |
| `494d006f` | 11 | 860 | 860 |
| `534ab9d9` | 150 | 860 | 860 |
| `5760df30` | 19 | 860 | 860 |
| `69b75edd` | 213 | 860 | 926 |
| `7bb6e240` | 22 | 926 | 926 |
| `8012ddc0` | 15 | 926 | 931 |
| `9551781c` | 49 | 931 | 931 |
| `98435f05` | 29 | 931 | 931 |
| `99ca5634` | 48 | 931 | 1088 |
| `9aacd884` | 31 | 1088 | 1088 |
| `a55926a3` | 28 | 1088 | 1088 |
| `a71f96e3` | 49 | 1088 | 1088 |
| `af5b69e9` | 74 | 1088 | 1088 |
| `b0581bf7` | 26 | 1088 | 1088 |
| `bf75dc08` | 78 | 1088 | 1088 |
| `bf75fb1e` | 15 | 1088 | 1088 |
| `d5c307c5` | 11 | 1088 | 1088 |
| `f590af8d` | 34 | 1088 | 1088 |
| `fc703ac5` | 22 | 1088 | 1088 |
| `ff7f4ad3` | 20 | 1088 | 1088 |

## Provenance and trace diagnostics

source contracts/extensions/ccd015-redemption-book-mia-stx.clar at 88c9087, sha256 `66bc78fe4d067b7f8535a57dd02a3c4283853880e55a13663315b7eb0074b1ec`. Only deployments with that exact code are counted.

| item | count |
|---|---|
| transactions | 1085 |
| no trace returned by stxer | 43 |
| trace decode errors | 0 |
| calls to a counted market instance | 197 |
| ... of which without a trace | 0 |
| ... of which decode errors | 0 |

| sim | counted instances |
|---|---|
| `00d661fb` | ccd015-redemption-book-mia-stx |
| `0164d4ec` | ccd015-redemption-book-mia-stx |
| `0c2915b9` | ccd015-redemption-book-mia-stx |
| `1c2b57b2` | ccd015-redemption-book-mia-stx |
| `2401338b` | ccd015-redemption-book-mia-stx |
| `46b1acd1` | ccd015-redemption-book-mia-stx |
| `494d006f` | ccd015-redemption-book-mia-stx |
| `534ab9d9` | ccd015-redemption-book-mia-stx |
| `5760df30` | ccd015-redemption-book-mia-stx |
| `69b75edd` | ccd015-redemption-book-mia-stx |
| `7bb6e240` | ccd015-redemption-book-mia-stx |
| `8012ddc0` | ccd015-redemption-book-mia-stx |
| `9551781c` | ccd015-redemption-book-mia-stx |
| `98435f05` | none |
| `99ca5634` | ccd015-redemption-book-mia-stx |
| `9aacd884` | ccd015-redemption-book-mia-stx |
| `a55926a3` | ccd015-redemption-book-mia-stx |
| `a71f96e3` | ccd015-redemption-book-mia-stx |
| `af5b69e9` | ccd015-redemption-book-mia-stx |
| `b0581bf7` | ccd015-redemption-book-mia-stx |
| `bf75dc08` | ccd015-redemption-book-mia-stx |
| `bf75fb1e` | ccd015-redemption-book-mia-stx |
| `d5c307c5` | ccd015-redemption-book-mia-stx |
| `f590af8d` | ccd015-redemption-book-mia-stx |
| `fc703ac5` | ccd015-redemption-book-mia-stx |
| `ff7f4ad3` | ccd015-redemption-book-mia-stx |

| excluded deployment (name@hash) | sims |
|---|---|
| ccd015-dev-pay-mia@bf7bd7f6cbfd | 13 |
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
