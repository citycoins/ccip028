// Port of simulations/stxer-mia-rung-rescale4.mjs.
import { test } from 'vitest';
import { Cl } from '@stacks/transactions';
import { world, ask, field, M, ONE } from './world';

test('4 rescales with an inactive member', async function () {
  const w = await world();
  const { X, Y, Z, EXTRA, R, check, call, read, mia, stx, offer } = w;
  const members = [X, Y, Z, EXTRA[0], EXTRA[1]];
  w.initAll();
  w.executeVia(w.PROPOSAL);
  const par = w.par();
  w.advance(1008);
  const r = R[1000];
  const xs = stx(X), xm = mia(X);
  const fills: { total: bigint; f: bigint }[] = [];
  for (let i = 0; i < 5; i++) {
    call(`member ${i} deposits 1M`, members[i], r, 'deposit', [Cl.uint(ONE)]);
    if (i === 4) break;
    const total = field(offer(r), 'amount')!;
    const keep = total / 2000n;
    const f = ask(total, par, 1000) - ask(keep, par, 1000);
    fills.push({ total, f });
    w.fill(`fill ${i + 1}: leave ~0.05%`, f);
    call(`sync ${i + 1}`, Z, r, 'sync');
    check(`scale after fill ${i + 1}`, read(r, 'get-state'), function v(x: string) { return x.includes(`(scale u${i + 1})`); });
  }
  call('X (inactive through 4 rescales) claims', X, r, 'claim');
  call('X withdraws', X, r, 'withdraw', [Cl.uint(10000000n * M)], function v(x: string) { return x.startsWith('(ok') || x === '(err u7006)'; });
  const got = stx(X) - xs, back = mia(X) - xm;
  const exact = fills.reduce(function a(acc, x, i) { return acc + x.f / (i === 0 ? 1n : 2000n ** BigInt(i)); }, 0n);
  check('X keeps the full first fill', got >= fills[0].f, true);
  check('X loss vs exact share under 1 STX', exact - got < 1000000n, true);
  check('X MIA back is dust (under 1 MIA)', back < M, true);
  for (let i = 1; i < 5; i++) {
    call(`member ${i} withdraws`, members[i], r, 'withdraw', [Cl.uint(10000000n * M)], function v(x: string) { return x.startsWith('(ok') || x === '(err u7006)'; });
  }
  check('rung MIA left is dust', mia(r), function z(v: bigint) { return v < M; });
  console.info(`rescale4: ${w.count()} checks passed`);
});
