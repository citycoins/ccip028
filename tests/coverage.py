"""Summarize Clarity line/function/branch coverage of the production contracts.

Merges every LCOV report the suites wrote to tests/.build/reports (run
`npm test` first). Generated projects only rebind principals, so line numbers
match the production sources. Mocks and fixtures are not counted.
"""
import re
import sys
from pathlib import Path

TESTS = Path(__file__).resolve().parent
sys.path.insert(0, str(TESTS / 'lib'))
from sources import BOOK, PINS, VAULT

ALIASES = {'vault': VAULT}  # tests/.build/vault-unit deploys the vault as `vault`
TARGETS = {Path(p).stem: p for p in PINS}


def merge(paths):
    records = {}
    for path in paths:
        current = None
        for line in path.read_text().splitlines():
            if line.startswith('SF:'):
                stem = Path(line[3:]).stem
                stem = ALIASES.get(stem, stem)
                stem = 'mia-rung' if re.fullmatch(r'mia-rung-\d+-v1', stem) else stem  # the 10 rungs, one source
                current = records.setdefault(stem, {'lines': {}, 'functions': {}, 'branches': {}}) if stem in TARGETS else None
            elif current is None:
                continue
            elif line.startswith('FN:'):
                current['functions'].setdefault(line[3:].split(',', 1)[1], 0)
            elif line.startswith('FNDA:'):
                count, key = line[5:].split(',', 1)
                current['functions'][key] = current['functions'].get(key, 0) + int(count)
            elif line.startswith('DA:'):
                key, count, *_ = line[3:].split(',')
                current['lines'][key] = current['lines'].get(key, 0) + int(count)
            elif line.startswith('BRDA:'):
                a, b, c, count = line[5:].split(',')
                key = ','.join([a, b, c])
                current['branches'][key] = current['branches'].get(key, 0) + (0 if count == '-' else int(count))
            elif line == 'end_of_record':
                current = None
    return records


# Branches no test can reach: defensive guards the other rules already rule
# out. Keyed by the source text of the branch line, with how many such misses
# are allowed; any other miss in these contracts fails `npm run coverage`.
UNREACHABLE = {
    'mia-rung': {
        'ERR_TOO_MANY_SHARES': 1,  # 10M cap x 3 rescales stays far below 1e18 shares
        '(begin': 1,  # roll-tail with an offer resting: under-10k leftovers leave the book
        'u0': 2,  # epoch-reserve clamps: claims never exceed the reserve/proceeds
        'true': 1,  # count-reserve-claim on a round with no reserve: a round closed by the last withdraw has no members left
        '(asserts! (> (+ resting amount) u0) ERR_ZERO_AMOUNT)': 1,  # push/deposit only call push-to-market with something to place or reprice
        '(asserts! (>= on-market (- amount have)) ERR_INSUFFICIENT)': 1,  # withdraw never takes more than held + on book
    },
    'mia-rung-dispatch': {},
    'ccip028-activate-mia-fair-redemption': {
        'ERR_BOOK_ALREADY_INITIALIZED': 1,  # hit by a deployed copy (tests/rungs coverage 4), recorded under the copy's name
    },
}


def gate(records):
    bad = []
    for name, allowed in UNREACHABLE.items():
        source = Path(TARGETS[name]).read_text().splitlines()
        left = dict(allowed)
        for key, count in sorted(records.get(name, {}).get('branches', {}).items()):
            line = source[int(key.split(',')[0]) - 1].strip()
            if count > 0:
                continue
            if left.get(line, 0) > 0:
                left[line] -= 1
            else:
                bad.append(f'{TARGETS[name]}:{key.split(",")[0]}: {line}')
    return bad


def main():
    reports = sorted((TESTS / '.build/reports').rglob('*.lcov'))
    if not reports:
        raise SystemExit('no coverage reports in tests/.build/reports; run `npm test` first')
    for name, record in sorted(merge(reports).items()):
        parts = []
        for kind, values in record.items():
            hit, total = sum(v > 0 for v in values.values()), len(values)
            parts.append(f'{kind} {hit}/{total}' + (f' ({100 * hit / total:.1f}%)' if total else ''))
        missed = sorted(k for k, v in record['functions'].items() if v == 0)
        print(f'{TARGETS[name]}\n  ' + ', '.join(parts) + (f'\n  functions never called: {", ".join(missed)}' if missed else ''))
    bad = gate(merge(reports))
    if bad:
        raise SystemExit('branches no test hits (add a test, or list them as unreachable in tests/coverage.py):\n  ' + '\n  '.join(bad))
    print('rungs, dispatch, proposal: every reachable branch is hit')


if __name__ == '__main__':
    main()
