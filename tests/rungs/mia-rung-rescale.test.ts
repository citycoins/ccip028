// Port of simulations/stxer-mia-rung-rescale.mjs.
import { test } from 'vitest';
import { Cl } from '@stacks/transactions';
import { world, ask, field, near, M, ONE } from './world';

test('rescale below MINT_FLOOR, and sold out below 1 MIA', async function () {
  const w = await world();
  const { X, Y, Z, R, check, call, read, mia, stx, offer } = w;
  w.initAll();
  w.executeVia(w.PROPOSAL);
  const par = w.par();
  w.advance(1008);

  // A: fill down to ~500 MIA -> unfilled-index below MINT_FLOOR -> rescale
  const r = R[1000];
  call('X deposits 1M in the 10% rung', X, r, 'deposit', [Cl.uint(ONE)]);
  const xs0 = stx(X);
  const f1 = ask(ONE, par, 1000) - ask(500n * M, par, 1000);
  w.fill('fill all but ~500 MIA', f1);
  // a rung keeps its partial-fill remainder seated, even under 10k MIA (bounty mxjgk5iw)
  const left = field(offer(r), 'amount') as bigint;
  check('~500 MIA stays on the book', left, function l(v: bigint) { return v > 400n * M && v < 600n * M; });
  call('sync after the fill', Z, r, 'sync');
  check('rescaled: scale = 1', read(r, 'get-state'), function v(x: string) { return x.includes('(scale u1)'); });
  call('Y joins the rescaled rung with 1M', Y, r, 'deposit', [Cl.uint(ONE)]);
  check('offer = left + 1M', field(offer(r), 'amount'), left + ONE);
  const f2 = ask(left + ONE, par, 1000) / 2n;
  w.fill('half of the grown offer fills', f2);
  const xm = mia(X), ym = mia(Y), ys = stx(Y);
  call('X withdraws all', X, r, 'withdraw', [Cl.uint(10000000n * M)]);
  call('Y withdraws all', Y, r, 'withdraw', [Cl.uint(10000000n * M)]);
  check('X gets half its ~500 MIA', mia(X) - xm, near(left / 2n, 1000n));
  check('X STX = fill 1 + its share of fill 2', stx(X) - xs0, near(f1 + f2 * left / (left + ONE), 2000n));
  check('Y gets half its 1M', mia(Y) - ym, near(ONE / 2n, 1000n));
  check('Y STX = its share of fill 2', stx(Y) - ys, near(f2 * ONE / (left + ONE), 2000n));
  check('10% rung empty', mia(r), function z(v: bigint) { return v <= 1000n; });

  // B: fill down to < 1 MIA -> below MINT_FLOOR / RESCALE -> treated as sold out
  const q = R[2000];
  call('X deposits 1M in the 20% rung', X, q, 'deposit', [Cl.uint(ONE)]);
  const xq = stx(X), xqm = mia(X);
  const f3 = ask(ONE, par, 2000) - ask(M / 2n, par, 2000);
  w.fill('fill all but ~0.5 MIA', f3);
  // the rung keeps the dust seated; the deposit below syncs, roll-tail pulls it back
  const dust = field(offer(q), 'amount') as bigint;
  check('under 1 MIA stays on the book', dust > 0n && dust < M, true);
  call('Y deposits: the old round closes, a new one starts', Y, q, 'deposit', [Cl.uint(ONE)], function e(v: string) { return v.includes('(epoch u1)'); });
  check('new round placed: 1M', field(offer(q), 'amount'), ONE);
  call('X claims the closed round', X, q, 'claim');
  check('X STX from the closed round', stx(X) - xq, near(f3, 10n));
  check('X got its leftover dust back', mia(X) - xqm, near(dust, 2n));
  const yq = mia(Y);
  call('Y withdraws its round', Y, q, 'withdraw', [Cl.uint(10000000n * M)]);
  check('Y got its full 1M', mia(Y) - yq, near(ONE, 2n));
  check('20% rung empty', mia(q), function z(v: bigint) { return v <= 2n; });
  console.info(`rescale: ${w.count()} checks passed`);
});
