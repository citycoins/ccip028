// Port of simulations/stxer-mia-rung-dust.mjs.
import { test } from 'vitest';
import { Cl } from '@stacks/transactions';
import { world, field, near, ok, M, PS, ONE } from './world';

test('uninitialized rung at execute, under-10k pooling, full-book entry', async function () {
  const w = await world();
  const { X, Y, Z, D, R, SELLERS, check, call, raw, mia, offer } = w;
  w.initAll([3750]);
  const r = R[250];
  call('X deposits 5k before execute', X, r, 'deposit', [Cl.uint(5000n * M)]);
  w.executeVia(w.PROPOSAL);
  check('uninitialized 3750 rung did not block activation', true, true);
  check('5k rung not placed (under 10k)', offer(r), 'none');
  call('push still places nothing', Z, r, 'push', [], '(ok false)');
  call('uninitialized rung push -> u7003', Z, R[3750], 'push', [], '(err u7003)');
  call('Y adds 3k: 8k, still waits', Y, r, 'deposit', [Cl.uint(3000n * M)]);
  check('still not placed', offer(r), 'none');
  call('Z adds 2k: 10k, placed', Z, r, 'deposit', [Cl.uint(2000n * M)]);
  check('10k in the book', field(offer(r), 'amount'), 10000n * M);
  const xm = mia(X);
  call('X withdraws all: 5k left drops under 10k', X, r, 'withdraw', [Cl.uint(10000000n * M)]);
  check('X got 5k', mia(X) - xm, 5000n * M);
  check('5k stays seated: only X\'s share leaves the book (bounty mxo4ye11 F)', field(offer(r), 'amount'), 5000n * M);
  check('nothing waits in the rung', mia(r), 0n);
  const ym = mia(Y), zm = mia(Z);
  call('Y withdraws all', Y, r, 'withdraw', [Cl.uint(10000000n * M)]);
  call('Z withdraws all', Z, r, 'withdraw', [Cl.uint(10000000n * M)]);
  check('Y got 3k', mia(Y) - ym, near(3000n * M, 2n));
  check('Z got 2k', mia(Z) - zm, near(2000n * M, 2n));
  check('rung empty', mia(r), function z(v: bigint) { return v <= 2n; });

  const par = w.par();
  const cheap = 100000n * M, cheapAsk = cheap * par / PS / 2n;
  for (const s of SELLERS) w.mint(s, 200000n * M);
  let placed = 0;
  for (const s of SELLERS) {
    if (Number(w.offers()) >= 40) break;
    if (ok(raw(D, s, 'place', [Cl.uint(cheap), Cl.uint(cheapAsk)]))) placed++;
  }
  check('book full: 40 regular offers at 50% par', w.offers(), 40n);
  call('a 41st regular offer at the same price -> u15003', D, SELLERS[placed + 5], 'place', [Cl.uint(cheap), Cl.uint(cheapAsk)], '(err u15003)');
  const q = R[1000];
  call('X deposits 1M into a rung while the book is full: accepted', X, q, 'deposit', [Cl.uint(ONE)]);
  check('rung at 90% par still enters the full book', field(offer(q), 'amount'), ONE);
  check('nothing waits in the rung', mia(q), 0n);
  const xm2 = mia(X);
  call('X withdraws all', X, q, 'withdraw', [Cl.uint(10000000n * M)]);
  check('X got its 1M back', mia(X) - xm2, ONE);
  const r35 = R[3500];
  call('Y deposits 1M into the 35% rung while full', Y, r35, 'deposit', [Cl.uint(ONE)]);
  check('35% rung enters too', field(offer(r35), 'amount'), ONE);
  check('book = 40 regular + 1 rung (X withdrew the other)', w.offers(), 41n);
  console.info(`dust: ${w.count()} checks passed`);
});
