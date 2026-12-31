"""Build tests/.build/fuzz-book: the book with invariants.clar and properties.clar appended.

Rewrites (test only): dependency principals; the DAO gate accepts the deployer;
min-deposit is 1000 micro-MIA so small fuzz values can deposit; epochs
last 0 blocks and the freeze never starts, so `clear` and withdrawals stay
reachable without burn blocks passing (tests/book walks the real epoch). The
mining treasury is an unfunded address no Rendezvous caller uses; the rewards
treasury keeps its mainnet principal, which nothing else funds, so the STX
dao-recall-stx sends there is exactly its balance. The vault is a stand-in
(mock-vault.clar) that forwards its STX, so `clear` pulls real STX from it.

With --short it builds tests/.build/fuzz-book-short instead: one call applies 3
fills to a position, not 50, sellers use 3 pools and budgets are small, so
positions fall behind the limit all the time (short.clar adds its own actions and
invariants). In the normal build no seller ever misses 50 fills.
"""
import sys
from pathlib import Path

TESTS = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(TESTS / 'lib'))
from sources import BOOK, DEV_PAY, VAULT, contract, project, replace_all, replace_form, write_project

HERE = Path(__file__).resolve().parent
DEPLOYER = 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM'
MINING_TREASURY_SINK = 'ST779JTAF4M4NBPH9FC8C78855HFQJ2R70A72XH7'


def shorten(source, invariants):
    source = replace_form(source, '(define-constant FILL_STEPS', '(define-constant FILL_STEPS (list u0 u1 u2))')
    invariants = replace_all(invariants, [
        ('(mod pool POOL_COUNT)', '(mod pool u3)'),
        # small budgets: a clear fills a part of a pool
        ('(define-public (rv-fund (amount uint))\n  (begin', '(define-public (rv-fund (raw uint))\n  (let ((amount (+ u1 (mod raw u10000000))))'),
        ('(define-public (rv-fund-vault (amount uint))\n  (begin', '(define-public (rv-fund-vault (raw uint))\n  (let ((amount (+ u1 (mod raw u10000000))))'),
        # 50 rounds of 3 fills
        ('(list u0 u1 u2 u3 u4 u5 u6 u7)', 'POOLS_CHEAPEST_FIRST'),
    ], 'invariants.clar')
    return source, invariants + '\n' + (HERE / 'short.clar').read_text()


def main(short=False):
    source, digest = contract(BOOK)
    source = replace_all(source, [
        ("'SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.extension-trait", '.extension-trait'),
        ("'SP1H1733V5MZ3SZ9XRW9FKYGEZT0JDGEB8Y634C7R.miamicoin-token-v2", '.mock-mia'),
        ("'SP466FNC0P7JWTNM2R9T199QRZN1MYEDTAR0KP27.miamicoin-token", '.mock-mia-v1'),
        ("'SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.ccd002-treasury-mia-mining-v3", f"'{MINING_TREASURY_SINK}"),
        ("'SPN4Y5QPGQA8882ZXW90ADC2DHYXMSTN8VAR8C3X.ccd014-pox5-staking-mia", "'STNHKEPYEPJ8ET55ZZ0M5A34J0R3N5FM2CMMMAZ6"),
        ('(define-data-var min-deposit uint (* u100000 MICRO_CITYCOINS))', '(define-data-var min-deposit uint u1000)'),
        # Rendezvous does not advance burn blocks: a week-long epoch would
        # never close. tests/book walks the real epoch and freeze.
        ('(define-constant EPOCH_LENGTH u1008)', '(define-constant EPOCH_LENGTH u0)'),
    ], BOOK)
    source = replace_form(source, '(define-read-only (is-frozen)', '(define-read-only (is-frozen) false)')
    source = replace_form(source, '(define-read-only (is-dao-or-extension)',
                          f"(define-read-only (is-dao-or-extension) (ok (asserts! (is-eq tx-sender '{DEPLOYER}) ERR_UNAUTHORIZED)))")
    invariants = (HERE / 'invariants.clar').read_text()
    if short:
        source, invariants = shorten(source, invariants)
    else:
        invariants += (HERE / 'properties.clar').read_text()
    dev_pay, dev_digest = contract(DEV_PAY)
    files = {
        DEV_PAY: replace_all(dev_pay, [
            ("'SP1H1733V5MZ3SZ9XRW9FKYGEZT0JDGEB8Y634C7R.miamicoin-token-v2", '.mock-mia'),
            # the developers are vested from the start, so pay-devs is reachable
            ('(define-constant DEV_VESTS_AT u1006600)', '(define-constant DEV_VESTS_AT u0)'),
        ], DEV_PAY),
        BOOK: source + '\n' + invariants,
    }
    files[VAULT] = (HERE / 'mock-vault.clar').read_text()
    for name in ['extension-trait', 'mock-mia', 'mock-mia-v1', 'sip-010-trait']:
        files[name] = (TESTS / 'harness/fixtures' / f'{name}.clar').read_text()
    write_project(project('fuzz-book-short' if short else 'fuzz-book'), files, {BOOK: digest, DEV_PAY: dev_digest})


if __name__ == '__main__':
    main('--short' in sys.argv[1:])
