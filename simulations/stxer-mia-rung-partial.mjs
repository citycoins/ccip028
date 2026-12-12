import { Cl } from '@stacks/transactions';
import { makeSim, X, Y, BOOK, PROPOSAL, R, ONE, M, near, uint, field, ask } from './_mia-rung-setup.mjs';

const s = makeSim('mia-rung-partial');

async function main() {
  await s.setup();
  await s.initAll();
  const r = R[1000];
  await s.call('X deposits 1M before execute', X, r, 'deposit', [Cl.uint(ONE)]);
  const xm0 = await s.mia(X);
  await s.call('X partial withdraw 300k before execute', X, r, 'withdraw', [Cl.uint(300000n * M)], '(ok (tuple (mia u300000000000) (stx u0)))');
  s.check('X got 300k back', (await s.mia(X)) - xm0, 300000n * M);
  s.check('rung holds 700k', await s.mia(r), 700000n * M);
  await s.executeVia(PROPOSAL);
  const par = uint(await s.read(BOOK, '(get-par-scaled)'));
  s.check('700k placed at execute', field(await s.offer(r), 'amount'), 700000n * M);
  await s.advance(1008);

  await s.call('Y deposits 700k', Y, r, 'deposit', [Cl.uint(700000n * M)]);
  const total = 1400000n * M;
  s.check('offer is 1.4M', field(await s.offer(r), 'amount'), total);
  const f = ask(total, par, 1000) / 2n;
  await s.fill('half the rung fills', f);
  const xm1 = await s.mia(X), xs1 = await s.stx(X);
  await s.call('X partial withdraw 100k after fill', X, r, 'withdraw', [Cl.uint(100000n * M)], function o(v) { return v.includes('(mia u100000000000)'); });
  s.check('X got exactly 100k MIA', (await s.mia(X)) - xm1, 100000n * M);
  s.check('X got its half of the fill as STX', (await s.stx(X)) - xs1, near(f / 2n, 10n));
  s.check('offer back in the book: 700k - 100k', field(await s.offer(r), 'amount'), near(600000n * M, 2n));
  const xm2 = await s.mia(X), xs2 = await s.stx(X);
  await s.call('X withdraws the rest', X, r, 'withdraw', [Cl.uint(10000000n * M)]);
  s.check('X got its last 250k', (await s.mia(X)) - xm2, near(250000n * M, 2n));
  s.check('X got no extra STX', (await s.stx(X)) - xs2, 0n);
  s.check('offer = Y remaining 350k', field(await s.offer(r), 'amount'), near(350000n * M, 2n));
  const ym = await s.mia(Y), ys = await s.stx(Y);
  await s.call('Y withdraws all', Y, r, 'withdraw', [Cl.uint(10000000n * M)]);
  s.check('Y got 350k MIA', (await s.mia(Y)) - ym, near(350000n * M, 2n));
  s.check('Y got its half of the fill', (await s.stx(Y)) - ys, near(f / 2n, 10n));
  s.check('rung empty', await s.mia(r), function z(v) { return v <= 2n; });
  s.check('offer gone', await s.offer(r), 'none');
  s.done();
}
main().catch(s.fail);
