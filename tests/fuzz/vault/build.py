"""Build tests/.build/fuzz-vault: the vault with harness.clar appended.

World: the harness fixtures (tests/harness/fixtures), except
- v6-market: the complete markets-sbtc-stx-jing-v6-5 source (upstream/,
  hash-checked) with its dependencies rebound and its real initializer run;
- the contracts in ./mocks: an adversarial v6-1 router (ignores per-leg mins,
  varies fill and price), a fee-charging Lazer oracle, an FT ledger that
  records vault outflows, and the Jing core matching v6-5.

Vault rewrite (test only): the DAO gate accepts the deployer, or the harness
flag rv-dao that only harness wrappers raise and drop again.
"""
import hashlib
import json
import sys
from pathlib import Path

TESTS = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(TESTS / 'lib'))
sys.path.insert(0, str(TESTS / 'harness'))
from sources import BOOK, VAULT, contract, project, replace_form, write_project
from build import REPLACEMENTS

HERE = Path(__file__).resolve().parent
DEPLOYER = 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM'
MARKET = 'markets-sbtc-stx-jing-v6-5'


def upstream_market():
    """The deployed v6-5 market bytes, checked against upstream/sources.json."""
    pins = json.loads((HERE / 'upstream/sources.json').read_text())
    source = (HERE / 'upstream' / f'{MARKET}.clar').read_text()
    digest = hashlib.sha256(source.encode()).hexdigest()
    if digest != pins[MARKET]['sha256']:
        raise SystemExit(f'upstream/{MARKET}.clar changed: {digest}')
    for old, new in [
        ("'SP3FBR2AGK5H9QBDH3EEN6DF8EK8JY7RX8QJ5SVTE.sip-010-trait-ft-standard.sip-010-trait", '.sip-010-trait.sip-010-trait'),
        ("'SPMV5HDZ4EMB8XY7HAYT3XW0DF7DZ4E8XEG2J1T8.pyth-lazer-oracle", '.mock-lazer-oracle'),
        ("'SPMV5HDZ4EMB8XY7HAYT3XW0DF7DZ4E8XEG2J1T8.pyth-lazer-decoder-v1", '.mock-lazer-oracle'),
        ('.jing-core-v6', '.mock-jing-core'),
        ('.jing-ladder-v1', '.mock-jing-ladder'),
    ]:
        source = source.replace(old, new)
    # run the real initializer at deployment with local assets and 100-unit minima
    return source + '\n(unwrap-panic (initialize current-contract .mock-ft .mock-ft u100 u100 u1 u45))\n', digest


def main():
    files = {p.stem: p.read_text() for p in sorted((TESTS / 'harness/fixtures').glob('*.clar'))}
    files.update({p.stem: p.read_text() for p in sorted((HERE / 'mocks').glob('*.clar'))})
    hashes = {}
    for n in (VAULT, BOOK):
        files[n], hashes[n] = contract(n)
    for n, s in files.items():
        for old, new in REPLACEMENTS:
            s = s.replace(old, new)
        files[n] = s
    files['v6-market'], hashes[MARKET] = upstream_market()
    files[VAULT] = replace_form(files[VAULT], '(define-public (is-dao-or-extension)',
                                f"(define-public (is-dao-or-extension) (ok (asserts! (or (is-eq tx-sender '{DEPLOYER}) (var-get rv-dao)) ERR_UNAUTHORIZED)))")
    files[VAULT] += '\n' + (HERE / 'harness.clar').read_text()
    # the vault reports each fuel to the book (note-fuel), which only extensions may call
    files['mock-base-dao'] += f'\n(map-set extensions .{VAULT} true)\n'
    write_project(project('fuzz-vault'), files, hashes)


if __name__ == '__main__':
    main()
