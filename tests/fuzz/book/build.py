"""Build tests/.build/fuzz-book: the book with invariants.clar appended.

Rewrites (test only): dependency principals; the DAO gate accepts the deployer;
min-deposit is 1000 micro-MIA so small fuzz values can deposit; epochs
last 0 blocks and the freeze never starts, so `clear` and withdrawals stay
reachable without burn blocks passing (tests/book walks the real epoch). The
mining treasury is an unfunded address no Rendezvous caller uses; the rewards
treasury keeps its mainnet principal, which nothing else funds, so the STX
dao-recall-stx sends there is exactly its balance. The vault is a stand-in
(mock-vault.clar) that forwards its STX, so `clear` pulls real STX from it.
"""
import sys
from pathlib import Path

TESTS = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(TESTS / 'lib'))
from sources import BOOK, DEV_PAY, VAULT, contract, project, replace_all, replace_form, write_project

HERE = Path(__file__).resolve().parent
DEPLOYER = 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM'
MINING_TREASURY_SINK = 'ST779JTAF4M4NBPH9FC8C78855HFQJ2R70A72XH7'


def main():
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
    source = replace_form(source, '(define-public (is-dao-or-extension)',
                          f"(define-public (is-dao-or-extension) (ok (asserts! (is-eq tx-sender '{DEPLOYER}) ERR_UNAUTHORIZED)))")
    dev_pay, dev_digest = contract(DEV_PAY)
    files = {
        DEV_PAY: replace_all(dev_pay, [
            ("'SP1H1733V5MZ3SZ9XRW9FKYGEZT0JDGEB8Y634C7R.miamicoin-token-v2", '.mock-mia'),
            # the developers are vested from the start, so pay-devs is reachable
            ('(define-constant DEV_VESTS_AT u1006600)', '(define-constant DEV_VESTS_AT u0)'),
        ], DEV_PAY),
        BOOK: source + '\n' + (HERE / 'invariants.clar').read_text(),
    }
    files[VAULT] = (HERE / 'mock-vault.clar').read_text()
    for name in ['extension-trait', 'mock-mia', 'mock-mia-v1', 'sip-010-trait']:
        files[name] = (TESTS / 'harness/fixtures' / f'{name}.clar').read_text()
    write_project(project('fuzz-book'), files, {BOOK: digest, DEV_PAY: dev_digest})


if __name__ == '__main__':
    main()
