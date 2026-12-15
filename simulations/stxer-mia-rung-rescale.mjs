import { Cl } from '@stacks/transactions';
import { makeSim, X, Y, Z, BOOK, PROPOSAL, R, ONE, M, near, uint, field, ask } from './_mia-rung-setup.mjs';

const s = makeSim('mia-rung-rescale');

async function main() {
  await s.setup();
  await s.initAll();
  await s.executeVia(PROPOSAL);
  const par = uint(await s.read(BOOK, '(get-par-scaled)'));
  await s.advance(1008);

  // A: fill down to ~500 MIA -> unfilled-index below MINT_FLOOR -> rescale
  const r = R[1000];
  await s.call('X deposits 1M in the 10% rung', X, r, 'deposit', [Cl.uint(ONE)]);
  const xs0 = await s.stx(X);
  const f1 = ask(ONE, par, 1000) - ask(500n * M, par, 1000);
  await s.fill('fill all but ~500 MIA', f1);
  // a partial fill leaving under 10k MIA is refunded to the rung (ccd015 dust rule)
  s.check('leftover under 10k left the book', await s.offer(r), 'none');
  const left = await s.mia(r);
  s.check('~500 MIA refunded to the rung', left, function l(v) { return v > 400n * M && v < 600n * M; });
  await s.call('sync after the fill', Z, r, 'sync');
  s.check('rescaled: scale = 1', await s.read(r, '(get-state)'), function v(x) { return x.includes('(scale u1)'); });
  await s.call('Y joins the rescaled rung with 1M', Y, r, 'deposit', [Cl.uint(ONE)]);
  s.check('offer = left + 1M', field(await s.offer(r), 'amount'), left + ONE);
  const f2 = ask(left + ONE, par, 1000) / 2n;
  await s.fill('half of the grown offer fills', f2);
  const xm = await s.mia(X), ym = await s.mia(Y), ys = await s.stx(Y);
  await s.call('X withdraws all', X, r, 'withdraw', [Cl.uint(10000000n * M)]);
  await s.call('Y withdraws all', Y, r, 'withdraw', [Cl.uint(10000000n * M)]);
  s.check('X gets half its ~500 MIA', (await s.mia(X)) - xm, near(left / 2n, 1000n));
  s.check('X STX = fill 1 + its share of fill 2', (await s.stx(X)) - xs0, near(f1 + f2 * left / (left + ONE), 2000n));
  s.check('Y gets half its 1M', (await s.mia(Y)) - ym, near(ONE / 2n, 1000n));
  s.check('Y STX = its share of fill 2', (await s.stx(Y)) - ys, near(f2 * ONE / (left + ONE), 2000n));
  s.check('10% rung empty', await s.mia(r), function z(v) { return v <= 1000n; });

  // B: fill down to < 1 MIA -> below MINT_FLOOR / RESCALE -> treated as sold out
  const q = R[2000];
  await s.call('X deposits 1M in the 20% rung', X, q, 'deposit', [Cl.uint(ONE)]);
  const xq = await s.stx(X), xqm = await s.mia(X);
  const f3 = ask(ONE, par, 2000) - ask(M / 2n, par, 2000);
  await s.fill('fill all but ~0.5 MIA', f3);
  s.check('dust under 10k left the book', await s.offer(q), 'none');
  const dust = await s.mia(q);
  s.check('under 1 MIA refunded to the rung', dust > 0n && dust < M, true);
  await s.call('Y deposits: the old round closes, a new one starts', Y, q, 'deposit', [Cl.uint(ONE)], function e(v) { return v.includes('(epoch u1)'); });
  s.check('new round placed: 1M', field(await s.offer(q), 'amount'), ONE);
  await s.call('X claims the closed round', X, q, 'claim');
  s.check('X STX from the closed round', (await s.stx(X)) - xq, near(f3, 10n));
  s.check('X got its leftover dust back', (await s.mia(X)) - xqm, near(dust, 2n));
  const yq = await s.mia(Y);
  await s.call('Y withdraws its round', Y, q, 'withdraw', [Cl.uint(10000000n * M)]);
  s.check('Y got its full 1M', (await s.mia(Y)) - yq, near(ONE, 2n));
  s.check('20% rung empty', await s.mia(q), function z(v) { return v <= 2n; });
  s.done();
}
main().catch(s.fail);
