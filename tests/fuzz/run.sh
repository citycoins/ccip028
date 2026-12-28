#!/usr/bin/env bash
# Rendezvous fuzzing of the book, the developer pay or the vault.
#   tests/fuzz/run.sh <book|book-short|dev-pay|vault> <invariant|test> [seed=20261105] [runs=1000]
# Builds tests/.build/fuzz-<target>, runs rv, writes the full log and a summary
# (status, counts, source hashes) to tests/.build/reports/fuzz/. Fails on a
# falsified invariant/property or any logged runtime error.
#
# The fuzz projects build as Clarity 7 / Epoch 4.1, as deployed (@stacks/rendezvous
# >= 1.2.0, clarinet-sdk 4.2). RV overrides the Rendezvous command (default: npx rv).
set -euo pipefail
cd "$(dirname "$0")/../.."
target="$1"; mode="$2"; seed="${3:-20261105}"; runs="${4:-1000}"
build=("tests/fuzz/$target/build.py")
case "$target" in
  book) contract=ccd015-redemption-book-mia-stx ;;
  # 3 fills per call instead of 50, so positions fall behind the limit
  book-short) contract=ccd015-redemption-book-mia-stx; build=(tests/fuzz/book/build.py --short) ;;
  dev-pay) contract=ccd015-dev-pay-mia ;;
  vault) contract=ccd016-swap-vault-mia-v2 ;;
  *) echo "unknown target: $target" >&2; exit 2 ;;
esac
python3 "${build[@]}"
project="tests/.build/fuzz-$target"
reports="tests/.build/reports/fuzz"; mkdir -p "$reports"
name="$target-$mode-$seed"
dial=()
if [ "$target" = vault ] && [ "$mode" = invariant ]; then
  dial=(--dial=tests/fuzz/stats-dialer.cjs); export RV_STATS="$reports/$name.stats.json"
fi
set +e
${RV:-npx rv} "$project" "$contract" "$mode" --runs="$runs" --seed="$seed" "${dial[@]}" > "$reports/$name.log" 2>&1
set -e
python3 tests/fuzz/summarize.py "$reports/$name.log" "$project/source-hashes.json" "$reports/$name"
