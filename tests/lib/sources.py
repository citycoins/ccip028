"""Shared helpers for the generated Clarinet projects under tests/.build.

Every suite tests the exact production sources. `contract()` reads one and
checks it against tests/source-hashes.json, so a changed contract fails the
build until the pin (and, if needed, the tests) are updated in one place.
"""
from pathlib import Path
import hashlib
import json
import shutil

TESTS = Path(__file__).resolve().parents[1]
ROOT = TESTS.parent
BUILD = TESTS / '.build'
PINS = json.loads((TESTS / 'source-hashes.json').read_text())

BOOK = 'ccd015-redemption-book-mia-stx'
VAULT = 'ccd016-swap-vault-mia-v2'
PROPOSAL = 'ccip028-activate-mia-fair-redemption'
RUNG = 'mia-rung'
DISPATCH = 'mia-rung-dispatch'
# the 10 seated rungs: one source, deployed as mia-rung-<bps>-v1
RUNG_BPS = (250, 500, 750, 1000, 1500, 2000, 2500, 3000, 3500, 3750)

# Clarity version and epoch of every generated contract (stubs and fixtures
# included). From Epoch 4.1 (mainnet burn block 979,500) a new contract can
# only be Clarity 7, so that is what the suites test.
CLARITY = 7
EPOCH = '4.1'


def epoch_of(version):
    """A fixture pinned to an older version (a stand-in for a mainnet contract)
    deploys in 4.0: Epoch 4.1 takes Clarity 7 only."""
    return '4.0' if version < 7 else EPOCH


def contract(name):
    """Return (source, sha256) of a pinned production contract."""
    [path] = [p for p in PINS if Path(p).stem == name]
    source = (ROOT / path).read_text()
    digest = hashlib.sha256(source.encode()).hexdigest()
    if digest != PINS[path]:
        raise SystemExit(f'{path} changed: sha256 {digest}, tests/source-hashes.json pins {PINS[path]}')
    return source, digest


def project(name):
    """Return a fresh tests/.build/<name> with contracts/ and settings/Devnet.toml."""
    out = BUILD / name
    if out.exists():
        shutil.rmtree(out)
    (out / 'contracts').mkdir(parents=True)
    (out / 'settings').mkdir()
    shutil.copy(ROOT / 'settings/Devnet.toml', out / 'settings/Devnet.toml')
    return out


def write_project(out, files, hashes, requirements=(), clarity=None):
    """Write contracts, Clarinet.toml and source-hashes.json for a generated project."""
    clarity = clarity or {}
    manifest = f'[project]\nname = "{out.name}"\ntelemetry = false\ncache_dir = "./.cache"\n'
    for contract_id in requirements:
        manifest += f'[[project.requirements]]\ncontract_id = "{contract_id}"\n'
    manifest += '[repl.analysis]\npasses = []\n'
    for name, source in files.items():
        (out / 'contracts' / f'{name}.clar').write_text(source)
        manifest += (f'\n[contracts.{name}]\npath = "contracts/{name}.clar"\n'
                     f'clarity_version = {clarity.get(name, CLARITY)}\nepoch = "{epoch_of(clarity.get(name, CLARITY))}"\n')
    (out / 'Clarinet.toml').write_text(manifest)
    (out / 'source-hashes.json').write_text(json.dumps(hashes, indent=2) + '\n')
    print('Built', out.relative_to(ROOT))


def replace_all(source, replacements, what):
    """Apply (old, new) pairs in order; every `old` must occur."""
    for old, new in replacements:
        if old not in source:
            raise SystemExit(f'{what}: expected {old!r}')
        source = source.replace(old, new)
    return source


def balanced(source, start):
    """Index just past the s-expression that opens at `start`."""
    depth = 0
    for i in range(start, len(source)):
        if source[i] == '(':
            depth += 1
        elif source[i] == ')':
            depth -= 1
            if depth == 0:
                return i + 1
    raise ValueError('unbalanced form')


def replace_form(source, head, new):
    """Replace the whole form that starts with `head`, e.g. '(define-public (f'."""
    start = source.index(head)
    return source[:start] + new + source[balanced(source, start):]
