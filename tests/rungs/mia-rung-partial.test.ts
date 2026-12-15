// Port of simulations/stxer-mia-rung-partial.mjs.
import { test } from 'vitest';
import { Cl } from '@stacks/transactions';
import { world, ask, field, near, M, ONE } from './world';

test('partial withdraws before execute and after a fill', async function () {
  const w = await world();
  const { X, Y, R, check, call, mia, stx, offer } = w;
  w.initAll();
  const r = R[1000];
  call('X deposits 1M before execute', X, r, 'deposit', [Cl.uint(ONE)]);
  const xm0 = mia(X);
  call('X partial withdraw 300k before execute', X, r, 'withdraw', [Cl.uint(300000n * M)], '(ok (tuple (mia u300000000000) (stx u0)))');
  check('X got 300k back', mia(X) - xm0, 300000n * M);
  check('rung holds 700k', mia(r), 700000n * M);
  w.executeVia(w.PROPOSAL);
  const par = w.par();
  check('700k placed at execute', field(offer(r), 'amount'), 700000n * M);
  w.advance(1008);

  call('Y deposits 700k', Y, r, 'deposit', [Cl.uint(700000n * M)]);
  const total = 1400000n * M;
  check('offer is 1.4M', field(offer(r), 'amount'), total);
  const f = ask(total, par, 1000) / 2n;
  w.fill('half the rung fills', f);
  const xm1 = mia(X), xs1 = stx(X);
  call('X partial withdraw 100k after fill', X, r, 'withdraw', [Cl.uint(100000n * M)], function o(v: string) { return v.includes('(mia u100000000000)'); });
  check('X got exactly 100k MIA', mia(X) - xm1, 100000n * M);
  check('X got its half of the fill as STX', stx(X) - xs1, near(f / 2n, 10n));
  check('offer back in the book: 700k - 100k', field(offer(r), 'amount'), near(600000n * M, 2n));
  const xm2 = mia(X), xs2 = stx(X);
  call('X withdraws the rest', X, r, 'withdraw', [Cl.uint(10000000n * M)]);
  check('X got its last 250k', mia(X) - xm2, near(250000n * M, 2n));
  check('X got no extra STX', stx(X) - xs2, 0n);
  check('offer = Y remaining 350k', field(offer(r), 'amount'), near(350000n * M, 2n));
  const ym = mia(Y), ys = stx(Y);
  call('Y withdraws all', Y, r, 'withdraw', [Cl.uint(10000000n * M)]);
  check('Y got 350k MIA', mia(Y) - ym, near(350000n * M, 2n));
  check('Y got its half of the fill', stx(Y) - ys, near(f / 2n, 10n));
  check('rung empty', mia(r), function z(v: bigint) { return v <= 2n; });
  check('offer gone', offer(r), 'none');
  console.info(`partial: ${w.count()} checks passed`);
});
