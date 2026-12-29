"""Build tests/.build/clairvoyance: the production contracts with the checks appended.

Clairvoyance reads its statements from comments in the contract itself, so each
<name>.clar here is appended to a copy. Rewrites (test only): dependency principals
are bound to the mocks of the vault unit tests, and calls through a contract constant
name the contract instead, because Clairvoyance can't follow the constant.
"""
import re
import sys
from pathlib import Path

TESTS = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(TESTS / 'lib'))
from sources import BOOK, DEV_PAY, VAULT, contract, project, replace_all, write_project

HERE = Path(__file__).resolve().parent
MOCKS = TESTS / 'vault/unit/mocks'
FIXTURES = TESTS / 'harness/fixtures'
# the simnet deployer: the checks name variables by their full principal
DEPLOYER = 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM'
BINDINGS = {
    'sbtc-token': 'token', 'token-stx-v-1-2': 'token',
    'markets-sbtc-stx-jing-v6-5': 'market',
    'swap-router-sbtc-stx-jing-v6-1': 'router',
    'dia-oracle': 'oracle', 'rfq-sbtc-stx-jing-v2-3': 'oracle',
    'base-dao': 'mock-base-dao', 'ccd002-treasury-mia-rewards-v3': 'treasury',
    'extension-trait': 'vault-trait',
    'miamicoin-token-v2': 'mock-mia', 'miamicoin-token': 'mock-mia-v1',
}
CHECKS = {DEV_PAY: 'dev-pay', VAULT: 'vault', BOOK: 'book'}
# in the order of deployment, before the three contracts
STAND_INS = [FIXTURES / 'sip-010-trait.clar', FIXTURES / 'mock-mia.clar', FIXTURES / 'mock-mia-v1.clar',
             FIXTURES / 'mock-base-dao.clar'] + [
    MOCKS / f'{name}.clar'
    for name in ['vault-trait', 'token', 'market', 'router', 'oracle', 'treasury']
]


def bind(source):
    for name, target in BINDINGS.items():
        source = re.sub(r"'S[PMT][A-Z0-9]+\." + re.escape(name) + r'(?![a-zA-Z0-9-])', '.' + target, source)
    for name, target in re.findall(r"\(define-constant ([A-Z0-9_]+) ('S\S+?\.[a-z0-9-]+|\.[a-z0-9-]+)\)", source):
        source = re.sub(r'(\(contract-call\?\s+)' + name + r'(?=\s)', r'\g<1>' + target, source)
    return source


def name_dao_answer(source, name):
    """Clairvoyance leaves the DAO's `is-extension` open, but a check can't write a call.
    So its answer about the immediate caller, whatever it is, gets a name."""
    return replace_all(source, [(
        """      (contract-call? .mock-base-dao
        is-extension contract-caller
      )
""", """      ;; #[clairvoyance((set-result (caller-is-extension bool)))]
      (contract-call? .mock-base-dao
        is-extension contract-caller
      )
""")], name)


def header(name, dependencies):
    """Tell Clairvoyance the contract's name and where its dependencies are."""
    lines = [f"(contract-id '{DEPLOYER}.{name})"]
    lines += [f"""(dependency '{DEPLOYER}.{d} "{d}.clar")""" for d in dependencies]
    return ''.join(f';;; {line}\n' for line in ['#[clairvoyance(', *lines, ')]']) + '\n'


def main():
    files = {path.stem: path.read_text() for path in STAND_INS}
    hashes = {}
    for name, checks in CHECKS.items():
        source, hashes[name] = contract(name)
        source = bind(source)
        if name != DEV_PAY:
            source = name_dao_answer(source, name)
        text = (HERE / f'{checks}.clar').read_text()
        for short, full in [('SELF', name), ('DAO', 'mock-base-dao')]:
            text = re.sub(rf"\b{short}\b(?=[.)])", f"'{DEPLOYER}.{full}", text)
        files[name] = header(name, files) + source + '\n' + text
    write_project(project('clairvoyance'), files, hashes)


if __name__ == '__main__':
    main()
