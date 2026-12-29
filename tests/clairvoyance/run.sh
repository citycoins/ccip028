#!/usr/bin/env bash
# Check the statements in dev-pay.clar, book.clar and vault.clar with Clairvoyance.
#   CLAIRVOYANCE=<path to the program> bash tests/clairvoyance/run.sh
# Clairvoyance says "checks passed" for a comment that it doesn't recognize, so a false
# statement has to be refused first.
set -euo pipefail
cd "$(dirname "$0")/../.."
tool="${CLAIRVOYANCE:-clairvoyance}"
python3 tests/clairvoyance/build.py
cd tests/.build/clairvoyance/contracts

sed 's/^;;     (result (err u15036))$/;;     (result (err u1))/' ccd015-dev-pay-mia.clar > false-statement.clar
! cmp -s ccd015-dev-pay-mia.clar false-statement.clar
if refusal=$("$tool" check false-statement.clar check-confirm-rapha 2>&1) || [[ "$refusal" != *"halting state"* ]]; then
  echo "A false statement wasn't refused, so the results would mean nothing:" >&2
  echo "$refusal" >&2
  exit 1
fi
rm false-statement.clar

for contract in ccd015-dev-pay-mia ccd016-swap-vault-mia-v2 ccd015-redemption-book-mia-stx; do
  mapfile -t checks < <(sed -n 's/^(define-public (\(check-[a-z-]*\).*/\1/p' "$contract.clar")
  echo "$contract: ${#checks[@]} checks"
  "$tool" check "$contract.clar" "${checks[@]}"
done
