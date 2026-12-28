# Trace coverage: ccd015-redemption-book-mia-stx

From `simulations/trace-coverage.mjs` on 2026-12-21, source at contracts/extensions/ccd015-redemption-book-mia-stx.clar (sha256 `0eaeeaf6c4ab…`): 26 simulations, 1088 transactions (44 without a trace), every evaluated expression read from the stxer debug traces.

The 26 simulations are the stxer forks of the 23 runs in [README-ccip028-simulations.md](README-ccip028-simulations.md) (ids from the tracked `results/`). A sim counts only where it deployed the exact pinned bytes. The forks start after Bitcoin block 979,500 (Epoch 4.1), so the sources ran as Clarity 7. The regenerate command writes the tool output only, without this paragraph:

```sh
IDS=$(git ls-files simulations/results | xargs grep -hoE 'mainnet/[0-9a-f]{32}' | sed 's#.*/##' | sort -u | paste -sd,)
node simulations/trace-coverage.mjs --source contracts/extensions/ccd015-redemption-book-mia-stx.clar --contract ccd015-redemption-book-mia-stx --clarity 7 --by-source --md --sims $IDS \
  > simulations/TRACE-COVERAGE-ccd015-redemption-book-mia-stx.md
```

| metric | value |
|---|---|
| expressions executed / total | 574 / 744 (77.2%) |
| code lines touched / total | 419 / 534 (78.5%) |
| function body lines touched / total (top-level definitions excluded) | 419 / 458 (91.5%) |
| branch nodes (if / match / asserts! / try! / unwrap! family; guard arms = pass and fail) | 78: 40 full, 34 partial, 4 never reached |

## Branches with one arm never taken (34)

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
| 382 | move | try! | one arm (pass only, fail never) |
| 383 | move | try! | one arm (pass only, fail never) |
| 385 | move | try! | one arm (pass only, fail never) |
| 429 | claim-one | try! | one arm (pass only, fail never) |
| 454 | clear | asserts! | one arm (pass only, fail never) |
| 455 | clear | asserts! | one arm (pass only, fail never) |
| 485 | clear | try! | one arm (pass only, fail never) |
| 486 | clear | try! | one arm (pass only, fail never) |
| 616 | calculate-par | if | one arm (else only) |
| 642 | get-mia-total-supply | unwrap-panic | one arm (pass only, fail never) |
| 646 | get-mia-total-supply | unwrap-panic | one arm (pass only, fail never) |
| 679 | claim-step | match | one arm (then only) |
| 710 | price-at | if | one arm (then only) |
| 773 | compounded | if | one arm (then only) |
| 815 | settle | try! | one arm (pass only, fail never) |
| 816 | settle | try! | one arm (pass only, fail never) |

## Branch nodes never reached (4)

| line | function | kind |
|---|---|---|
| 494 | clear | try! |
| 495 | clear | try! |
| 581 | get-position | match |
| 601 | preview-clear | match |

## Uncovered code lines by function

| function | lines |
|---|---|
| (top) | 40, 45, 46, 47, 48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 59, 60, 62, 66, 69, 71, 75, 80, 83, 84, 85, 87, 88, 89, 90, 93, 94, 97, 98, 99, 100, 101, 102, 103, 104, 108, 109, 111, 118, 119, 123, 124, 126, 129, 130, 134, 136, 137, 144, 145, 146, 147, 148, 149, 150, 151, 152, 157, 158, 159, 160, 161, 163, 167, 168, 169, 170, 171, 172, 173, 174, 175 |
| get-info | 653, 654, 655, 656, 657, 659, 660, 661, 662, 663, 664, 665, 666, 667, 669 |
| preview-clear | 593, 594, 595, 597, 598, 599, 600, 601, 602, 603 |
| get-position | 581, 582, 583, 584, 585, 587 |
| clear | 494, 495 |
| get-pool | 569, 570 |
| callback | 197 |
| get-par-ustx | 535 |
| get-par-ustx-per-1m-mia | 540 |
| get-pools | 576 |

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
| `00c6d529` | 34 | 0 | 0 |
| `0af0775d` | 213 | 0 | 820 |
| `183ec6bb` | 19 | 820 | 820 |
| `19c6944b` | 51 | 820 | 1029 |
| `22d025f1` | 6 | 1029 | 1029 |
| `2db2b2b4` | 49 | 1029 | 1029 |
| `412e6e7f` | 15 | 1029 | 1047 |
| `53cf991a` | 20 | 1047 | 1051 |
| `58192ad3` | 26 | 1051 | 1051 |
| `64f8f5df` | 74 | 1051 | 1051 |
| `74e47aec` | 21 | 1051 | 1052 |
| `97ce899f` | 11 | 1052 | 1052 |
| `9b7846ff` | 49 | 1052 | 1052 |
| `b2379af7` | 22 | 1052 | 1052 |
| `b69ddc97` | 15 | 1052 | 1052 |
| `bd78cd6e` | 15 | 1052 | 1052 |
| `bdfe530a` | 11 | 1052 | 1052 |
| `c2aae930` | 73 | 1052 | 1105 |
| `c832705b` | 29 | 1105 | 1105 |
| `c93a20f2` | 150 | 1105 | 1105 |
| `c99ed113` | 28 | 1105 | 1105 |
| `d59251a3` | 22 | 1105 | 1105 |
| `e16970d9` | 15 | 1105 | 1105 |
| `ecfb57d3` | 31 | 1105 | 1105 |
| `f0f4ca8e` | 78 | 1105 | 1105 |
| `fa72adfc` | 11 | 1105 | 1105 |

## Provenance and trace diagnostics

source contracts/extensions/ccd015-redemption-book-mia-stx.clar, sha256 `0eaeeaf6c4ab57d53ab068bd036f155d1cafcf40a6ecc64f7d3f393f9ddc31cd`. Only deployments with that exact code are counted.

| item | count |
|---|---|
| transactions | 1088 |
| no trace returned by stxer | 44 |
| trace decode errors | 0 |
| calls to a counted market instance | 198 |
| ... of which without a trace | 0 |
| ... of which decode errors | 0 |

| sim | counted instances |
|---|---|
| `00c6d529` | ccd015-redemption-book-mia-stx |
| `0af0775d` | ccd015-redemption-book-mia-stx |
| `183ec6bb` | ccd015-redemption-book-mia-stx |
| `19c6944b` | ccd015-redemption-book-mia-stx |
| `22d025f1` | ccd015-redemption-book-mia-stx |
| `2db2b2b4` | ccd015-redemption-book-mia-stx |
| `412e6e7f` | ccd015-redemption-book-mia-stx |
| `53cf991a` | ccd015-redemption-book-mia-stx |
| `58192ad3` | ccd015-redemption-book-mia-stx |
| `64f8f5df` | ccd015-redemption-book-mia-stx |
| `74e47aec` | ccd015-redemption-book-mia-stx |
| `97ce899f` | ccd015-redemption-book-mia-stx |
| `9b7846ff` | ccd015-redemption-book-mia-stx |
| `b2379af7` | ccd015-redemption-book-mia-stx |
| `b69ddc97` | ccd015-redemption-book-mia-stx |
| `bd78cd6e` | ccd015-redemption-book-mia-stx |
| `bdfe530a` | ccd015-redemption-book-mia-stx |
| `c2aae930` | ccd015-redemption-book-mia-stx |
| `c832705b` | none |
| `c93a20f2` | ccd015-redemption-book-mia-stx |
| `c99ed113` | ccd015-redemption-book-mia-stx |
| `d59251a3` | ccd015-redemption-book-mia-stx |
| `e16970d9` | ccd015-redemption-book-mia-stx |
| `ecfb57d3` | ccd015-redemption-book-mia-stx |
| `f0f4ca8e` | ccd015-redemption-book-mia-stx |
| `fa72adfc` | ccd015-redemption-book-mia-stx |

| excluded deployment (name@hash) | sims |
|---|---|
| ccd015-dev-pay-mia@bf7bd7f6cbfd | 13 |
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
