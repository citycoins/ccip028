import { Cl } from '@stacks/transactions';
import { makeSim, X, Y, Z, BOOK, PROPOSAL, R, ONE, M, PS, uint, field, ask } from './_mia-rung-setup.mjs';

const s = makeSim('mia-rung-offer-age');

async function main() {
  await s.setup();
  await s.initAll();
  await s.call('Z deposits 1M in the 5% rung', Z, R[500], 'deposit', [Cl.uint(ONE)]);
  await s.executeVia(PROPOSAL);
  const par = uint(await s.read(BOOK, '(get-par-scaled)'));
  await s.advance(1008);

  const honest = 1000000n * M, honestAsk = honest * par / PS * 99n / 100n;
  await s.call('Y (honest) offers 1M at 99% par', Y, BOOK, 'place-offer', [Cl.uint(honest), Cl.uint(honestAsk)]);
  await s.advance(2);
  await s.call('X (attacker) places 1M at par, same block as the cross', X, BOOK, 'place-offer', [Cl.uint(ONE), Cl.uint(ONE * par / PS)]);
  s.check('X offer not fillable yet', await s.read(BOOK, `(fillable? '${X})`), 'false');
  s.check('Y offer fillable', await s.read(BOOK, `(fillable? '${Y})`), 'true');
  s.check('rung always fillable', await s.read(BOOK, `(fillable? '${R[500]})`), 'true');
  const rungAsk = ask(ONE, par, 500);
  const budget = rungAsk + honestAsk + ONE * par / PS;
  const xs = await s.stx(X), ys = await s.stx(Y);
  await s.fill('cross with enough STX for everyone', budget);
  s.check('5% rung filled first', await s.offer(R[500]), 'none');
  s.check('honest Y filled', (await s.stx(Y)) - ys, honestAsk);
  s.check('attacker X got nothing', (await s.stx(X)) - xs, 0n);
  s.check('X offer still in the book', field(await s.offer(X), 'amount'), ONE);

  await s.call('X reprices with change-offer: clock restarts', X, BOOK, 'change-offer', [Cl.none(), Cl.uint(ONE * par / PS - 1n)]);
  s.check('X not fillable after change-offer', await s.read(BOOK, `(fillable? '${X})`), 'false');
  await s.advance(2);
  s.check('X fillable 2 burn blocks later', await s.read(BOOK, `(fillable? '${X})`), 'true');
  await s.call('cross after 2 burn blocks', Z, BOOK, 'cross-book');
  s.check('X filled once its offer aged', (await s.stx(X)) - xs, ONE * par / PS - 1n);
  s.done();
}
main().catch(s.fail);
