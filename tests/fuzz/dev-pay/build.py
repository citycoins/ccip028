"""Build tests/.build/fuzz-dev-pay: the developer-pay contract with checks.clar appended.

Rewrites (test only): MIA v2 is a mock, the two developers are simnet accounts, so
Rendezvous calls as them too, and the pay is vested from the start.
"""
import sys
from pathlib import Path

TESTS = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(TESTS / 'lib'))
from sources import DEV_PAY, contract, project, replace_all, write_project

HERE = Path(__file__).resolve().parent


def main():
    source, digest = contract(DEV_PAY)
    source = replace_all(source, [
        ("'SP1H1733V5MZ3SZ9XRW9FKYGEZT0JDGEB8Y634C7R.miamicoin-token-v2", '.mock-mia'),
        ("'SP3PG1594FP1PS252REV00W2SB08VQ0PTZRJ872SG", "'ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5"),
        ("'SP3ESHH5K4RDSN7Z0CE1X4S674FT85HZW7DAR1HT0", "'ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG"),
        ('(define-constant DEV_VESTS_AT u1006600)', '(define-constant DEV_VESTS_AT u0)'),
    ], DEV_PAY)
    files = {DEV_PAY: source + '\n' + (HERE / 'checks.clar').read_text()}
    for name in ['mock-mia', 'sip-010-trait']:
        files[name] = (TESTS / 'harness/fixtures' / f'{name}.clar').read_text()
    write_project(project('fuzz-dev-pay'), files, {DEV_PAY: digest})


if __name__ == '__main__':
    main()
