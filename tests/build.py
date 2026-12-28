"""Build the generated Clarinet projects under tests/.build.

    python3 tests/build.py                 # all projects
    python3 tests/build.py harness         # some of them
    python3 tests/build.py --check         # and run `clarinet check` on each
"""
import os
import shutil
import subprocess
import sys
from pathlib import Path

TESTS = Path(__file__).resolve().parent
PROJECTS = {
    'harness': 'harness/build.py',
    'book-real': 'book/build.py',
    'activation': 'activation/build.py',
    'vault-unit': 'vault/unit/build.py',
    'fuzz-book': 'fuzz/book/build.py',
    'fuzz-book-short': 'fuzz/book/build.py --short',
    'fuzz-dev-pay': 'fuzz/dev-pay/build.py',
    'fuzz-vault': 'fuzz/vault/build.py',
    'clairvoyance': 'clairvoyance/build.py',
}


def clarinet():
    found = shutil.which('clarinet') or str(Path.home() / '.cargo/bin/clarinet')
    if not os.access(found, os.X_OK):
        raise SystemExit('--check needs the clarinet CLI on PATH')
    return found


def main(args):
    check = '--check' in args
    names = [a for a in args if not a.startswith('--')] or list(PROJECTS)
    for name in names:
        script, *flags = PROJECTS[name].split()
        subprocess.run([sys.executable, str(TESTS / script), *flags], check=True)
        if check:
            manifest = TESTS / '.build' / name / 'Clarinet.toml'
            result = subprocess.run([clarinet(), 'check', '--manifest-path', str(manifest)],
                                    capture_output=True, text=True)
            if result.returncode:
                print(result.stdout + result.stderr)
                raise SystemExit(f'clarinet check failed: {name}')
            print('Checked', name)


if __name__ == '__main__':
    main(sys.argv[1:])
