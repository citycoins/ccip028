// Port of simulations/stxer-mia-rung-offer-age.mjs: a regular offer fills only
// 2 burn blocks after it was placed or changed; rungs are exempt.
import { test } from 'vitest';
import { Cl } from '@stacks/transactions';
import { world, ask, field, M, PS, ONE } from './world';

test('a fresh regular offer at par cannot be evicted-and-crossed in one block; adding MIA restarts the clock, a lower price does not', async function () {
  const w = await world();
  const { X, Y, Z, R, BOOK, check, call, read, stx, offer } = w;
  w.initAll();
  call('Z deposits 1M in the 5% rung', Z, R[500], 'deposit', [Cl.uint(ONE)]);
  w.executeVia(w.PROPOSAL);
  const par = w.par();
  w.advance(1008);
  const fillable = function fillable(who: string) { return read(BOOK, 'fillable?', [Cl.principal(who)]); };

  const honest = 1000000n * M, honestAsk = honest * par / PS * 99n / 100n;
  call('Y (honest) offers 1M at 99% par', Y, BOOK, 'place-offer', [Cl.uint(honest), Cl.uint(honestAsk)]);
  w.advance(2);
  call('X (attacker) places 1M at par, same block as the cross', X, BOOK, 'place-offer', [Cl.uint(ONE), Cl.uint(ONE * par / PS)]);
  check('X offer not fillable yet', fillable(X), 'false');
  check('Y offer fillable', fillable(Y), 'true');
  check('rung always fillable', fillable(R[500]), 'true');
  const rungAsk = ask(ONE, par, 500);
  const budget = rungAsk + honestAsk + ONE * par / PS;
  const xs = stx(X), ys = stx(Y);
  w.fill('cross with enough STX for everyone', budget);
  check('5% rung filled first', offer(R[500]), 'none');
  check('honest Y filled', stx(Y) - ys, honestAsk);
  check('attacker X got nothing', stx(X) - xs, 0n);
  check('X offer still in the book', field(offer(X), 'amount'), ONE);

  call('X lowers its price: keeps its age (bounty mxo4ye11 B)', X, BOOK, 'change-offer', [Cl.none(), Cl.uint(ONE * par / PS - 1n)]);
  check('X still fillable after a lower price', fillable(X), 'true');
  call('X adds MIA: clock restarts', X, BOOK, 'change-offer', [Cl.some(Cl.uint(M)), Cl.uint(ONE * par / PS - 1n)]);
  check('X not fillable after adding MIA', fillable(X), 'false');
  w.advance(2);
  check('X fillable 2 burn blocks later', fillable(X), 'true');
  call('cross after 2 burn blocks', Z, BOOK, 'cross-book');
  check('X filled once its offer aged', stx(X) - xs, ONE * par / PS - 1n);
  console.info(`offer-age: ${w.count()} checks passed`);
});
