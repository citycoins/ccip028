"""Build tests/.build/harness: the book and vault in a local Jing world.

Used by the activation, book and vault suites. The production book and vault
are deployed unchanged except for their dependency principals, which point to
the fixtures in tests/harness/fixtures:

- v6-market      Jing market (adapted v6 fixture: 6 seats, pre-initialized)
- mock-router    swap router v6-1 (sells at the oracle mid, records the call)
- mock-*         sBTC/wSTX ledger, MIA v1/v2, DIA, native RFQ price, Pyth
                 Lazer, DAO, rewards treasury
- mock-book-*    an extension and 51 sellers that act on the book as contracts

The mining treasury and PoX-5 staking are plain devnet accounts.
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'lib'))
from sources import BOOK, DEV_PAY, VAULT, balanced, contract, project, write_project

HERE = Path(__file__).resolve().parent

REPLACEMENTS = [
    ("'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.markets-sbtc-stx-jing-v6-5", '.v6-market'),
    ("'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.swap-router-sbtc-stx-jing-v6-1", '.mock-router'),
    ("'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.rfq-sbtc-stx-jing-v2-3", '.mock-native'),
    ("'SM3VDXK3WZZSA84XXFKAFAF15NNZX32CTSG82JFQ4.sbtc-token", '.mock-ft'),
    ("'SM1793C4R5PZ4NS4VQ4WMP7SKKYVH8JZEWSZ9HCCR.token-stx-v-1-2", '.mock-ft'),
    ("'SP1G48FZ4Y7JY8G2Z0N51QTCYGBQ6F4J43J77BQC0.dia-oracle", '.mock-dia'),
    ("'SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.base-dao", '.mock-base-dao'),
    ("'SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.extension-trait", '.extension-trait'),
    ("'SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.ccd002-treasury-mia-rewards-v3", '.mock-treasury'),
    ("'SP1H1733V5MZ3SZ9XRW9FKYGEZT0JDGEB8Y634C7R.miamicoin-token-v2", '.mock-mia'),
    ("'SP466FNC0P7JWTNM2R9T199QRZN1MYEDTAR0KP27.miamicoin-token", '.mock-mia-v1'),
    ("'SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.ccd002-treasury-mia-mining-v3", "'ST3NBRSFKX28FQ2ZJ1MAKX58HKHSDGNV5N7R21XCP"),
    ("'SPN4Y5QPGQA8882ZXW90ADC2DHYXMSTN8VAR8C3X.ccd014-pox5-staking-mia", "'STNHKEPYEPJ8ET55ZZ0M5A34J0R3N5FM2CMMMAZ6"),
    ('"sbtc-token"', '"mock-ft"'),
    # dev pay at test scale: a 4,500 uMIA cap (book) and vesting at burn block 2,000 (dev pay)
    ('(define-constant DEV_MIA_TOTAL u20000000000000)', '(define-constant DEV_MIA_TOTAL u4500)'),
    ('(define-constant DEV_VESTS_AT u1006600)', '(define-constant DEV_VESTS_AT u2000)'),
]

# Test scale for the book's two dust limits. tests/book/build.py leaves them
# at their production values.
DUST_LIMITS = [
    # the tests trade micro-MIA: only a single leftover micro-MIA counts as dust
    ('(define-constant MIN_POOL_MIA MICRO_CITYCOINS)', '(define-constant MIN_POOL_MIA u2)'),
    # and budgets are a few uSTX: only an empty budget buys nothing
    ('(define-constant MIN_CLEAR_USTX u1000000)', '(define-constant MIN_CLEAR_USTX u1)'),
]

BOOK_EXTENSION = ''';; Test-only extension that forwards admin calls through contract-caller.
(define-public (set-paused (paused bool))
  (contract-call? .ccd015-redemption-book-mia-stx set-paused paused)
)
(define-public (set-min-deposit (amount uint))
  (contract-call? .ccd015-redemption-book-mia-stx set-min-deposit amount)
)
(define-public (update-par)
  (contract-call? .ccd015-redemption-book-mia-stx update-par)
)
'''

BOOK_SELLER = '''(define-public (deposit (pool uint) (amount uint))
  (as-contract? ((with-ft .mock-mia "miamicoin" amount))
    (try! (contract-call? .ccd015-redemption-book-mia-stx deposit pool amount))))
(define-public (withdraw (amount uint))
  (as-contract? () (try! (contract-call? .ccd015-redemption-book-mia-stx withdraw amount))))
(define-public (move (pool uint) (allowance uint))
  (as-contract? ((with-ft .mock-mia "miamicoin" allowance))
    (try! (contract-call? .ccd015-redemption-book-mia-stx move pool))))
(define-public (claim)
  (as-contract? () (try! (contract-call? .ccd015-redemption-book-mia-stx claim))))
'''


def market(s):
    """Bring the v6 market fixture up to the v6-5 API the vault calls, plus test hooks."""
    # pending-escrow getter (read by the vault)
    if '(define-read-only (get-token-x-pending-deposit' not in s:
        s += ('\n(define-map token-x-pending-deposits principal {amount: uint, limit: uint, spread-bps: (optional uint), submitted-at: uint})\n'
              '(define-read-only (get-token-x-pending-deposit (depositor principal)) (map-get? token-x-pending-deposits depositor))\n')
    # v6-5 deposit / limit entry points have no update argument
    for fn, sig, args in [
        ('deposit-token-x', '(amount uint) (limit-price uint) (spread-bps (optional uint)) (t <ft-trait>) (asset-name (string-ascii 128))',
         'amount limit-price spread-bps 0x t asset-name'),
        ('set-token-x-limit', '(limit-price uint) (spread-bps (optional uint))', 'limit-price spread-bps 0x'),
    ]:
        assert s.count(f'(define-public ({fn}\n') == 1, fn
        s = s.replace(f'(define-public ({fn}\n', f'(define-public ({fn}-fixture-v6\n')
        assert s.count(f'  ({fn} ') == 1, fn
        s = s.replace(f'  ({fn} ', f'  ({fn}-fixture-v6 ')
        s += f'(define-public ({fn} {sig}) ({fn}-fixture-v6 {args}))\n'
    # v6-5 rebate getter: an empty update is the base 20 bps, otherwise the
    # update's leading bytes encode the rebate (not a signed price)
    if '(define-read-only (get-taker-rebate-bps-for ' not in s:
        s += ('\n;; fixture only: update carries the rebate getter result, not a signed price.\n'
              '(define-read-only (get-taker-rebate-bps-for (update (buff 8192)))\n'
              '  (if (is-eq (len update) u0) u20\n'
              '    (buff-to-uint-be (unwrap-panic (as-max-len? update u16)))))\n')
    # test hooks: park the vault's order, force a zero mid
    s += ('\n(define-public (test-park (who principal)) (park-token-x (var-get current-cycle) '
          '(contract-call? .mock-lazer-oracle get-mid) who (get-token-x-depositors (var-get current-cycle))))\n')
    start = s.index('(define-public (refresh-mid')
    end = balanced(s, start)
    original = s[start:end]
    first = original.index('\n') + 1
    body = original[first:].rsplit(')', 1)[0]
    s = s[:start] + original[:first] + ' (if (var-get test-zero-mid) (ok u0) ' + body + '))' + s[end:]
    s = '(define-data-var test-zero-mid bool false)\n(define-public (test-zero-price (b bool)) (ok (var-set test-zero-mid b)))\n' + s
    # test hook: fund the pending bucket with a real token transfer (the
    # fixture has the pending getter but no deposit path that fills it)
    s += '''
;; Fund the pending bucket with a real token transfer. The older market fixture
;; has a pending getter but no deposit path that populates it.
(define-public (test-fund-pending (who principal) (amount uint))
  (begin
    (try! (contract-call? .mock-ft transfer amount tx-sender current-contract none))
    (ok (map-set token-x-pending-deposits who {
      amount: amount, limit: u32000000000000, spread-bps: none,
      submitted-at: stacks-block-time }))))
'''
    return s


def harness_files(dust_limits=DUST_LIMITS):
    """Return ({name: source}, {production name: sha256}) of the harness project."""
    files = {p.stem: p.read_text() for p in sorted((HERE / 'fixtures').glob('*.clar'))}
    files['mock-book-extension'] = BOOK_EXTENSION
    for index in range(51):
        files[f'mock-book-seller-{index}'] = BOOK_SELLER
    hashes = {}
    for n in (VAULT, DEV_PAY, BOOK):
        files[n], hashes[n] = contract(n)
    for n, s in files.items():
        for old, new in REPLACEMENTS + dust_limits:
            s = s.replace(old, new)
        if n == 'v6-market':
            s = market(s)
        files[n] = s
    return files, hashes


if __name__ == '__main__':
    write_project(project('harness'), *harness_files())
