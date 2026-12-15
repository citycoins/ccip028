"""Archive RV counts, runtime failures and source identities; fail closed.

Every runtime error fails the run, except a KNOWN one: a runtime error block
whose stack trace and error match an entry below exactly. Known errors are
counted and reported separately; they are findings, not noise.
"""
import sys,re,json
from pathlib import Path

# (contract:function in the stack trace, function that failed, error, why)
WHY_SUM = ('the DAO passed legs that sum past the largest uint: the split-sum guard aborts '
           'the call (rolled back, nothing moves) instead of returning u16040')
WHY_ADD = ('change-offer adds a near-max-uint add-amount to the resting amount: the sum '
           'aborts the call (rolled back, nothing moves) before the MAX_PER_TRANSACTION check '
           'would return u15001')
KNOWN = [
    ('ccd015-redemption-book-mia-stx:change-offer', '_native_:native_add', 'ArithmeticOverflow', WHY_ADD),
    ('ccd016-swap-vault-mia-v2:router-swap-split', '_native_:native_add', 'ArithmeticOverflow', WHY_SUM),
    ('ccd016-swap-vault-mia-v2:router-swap-split-dia', '_native_:native_add', 'ArithmeticOverflow', WHY_SUM),
]

log,hashes,out=map(Path,sys.argv[1:])
s=re.sub(r'\x1b\[[0-9;]*m','',log.read_text())
match=re.search(r'OK,.*?passed after (\d+) runs',s)
runtime=len(re.findall(r'\(runtime\)',s))
blocks=s.split('Runtime error while interpreting')[1:]
def known(block):
    trace=block.split('Stack Trace:')[1] if 'Stack Trace:' in block else ''
    return next((why for entry,fn,err,why in KNOWN
                 if f'Error: {err}' in block and f'.{entry}\n' in trace and f'\n{fn}\n' in trace), None)
reasons=[known(b) for b in blocks]
known_errors=sum(1 for r in reasons if r)
unknown=runtime-known_errors
attempted=int(match[1]) if match else 0
passed=s.count('[PASS]')
result={'status':'passed' if match and not unknown else 'failed','attemptedRuns':attempted,'passedChecks':passed,'discardedRuns':attempted-passed if match else 0,
 'runtimeErrors':runtime,'knownRuntimeErrors':known_errors,'known':sorted({r for r in reasons if r}),
 'sourceHashes':json.loads(hashes.read_text()),'log':str(log)}
out.with_suffix('.json').write_text(json.dumps(result,indent=2)+'\n')
start=s.find('EXECUTION STATISTICS')
out.with_suffix('.txt').write_text((json.dumps(result,indent=2)+'\n'+(s[start:] if start>=0 else s[-3000:])).rstrip()+'\n')
print(json.dumps({k:v for k,v in result.items() if k!='known'}))
for r in result['known']: print(f'known runtime error ({known_errors}x): {r}')
if result['status']!='passed':sys.exit(1)
