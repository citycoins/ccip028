import { Cl } from '@stacks/transactions';
import { makeSim, NODE, MIA, X, Y, Z, BOOK, PROPOSAL, R, ONE, M, PS, near, uint, field } from './_mia-rung-setup.mjs';

const s = makeSim('mia-rung-dust');

async function main() {
  const holders = (await (await fetch(`${NODE}/extended/v1/tokens/ft/${MIA}::miamicoin/holders?limit=200`)).json()).results
    .filter(function h(x) { return BigInt(x.balance) >= 200000n * M && !x.address.includes('.') && ![X, Y, Z].includes(x.address); })
    .map(function a(x) { return x.address; });
  await s.setup();
  await s.initAll([3750]);
  const r = R[250];
  await s.call('X deposits 5k before execute', X, r, 'deposit', [Cl.uint(5000n * M)]);
  await s.executeVia(PROPOSAL);
  s.check('uninitialized 3750 rung did not block activation', true, true);
  s.check('5k rung not placed (under 10k)', await s.offer(r), 'none');
  await s.call('push still places nothing', Z, r, 'push', [], '(ok false)');
  await s.call('uninitialized rung push -> u7003', Z, R[3750], 'push', [], '(err u7003)');
  await s.call('Y adds 3k: 8k, still waits', Y, r, 'deposit', [Cl.uint(3000n * M)]);
  s.check('still not placed', await s.offer(r), 'none');
  await s.call('Z adds 2k: 10k, placed', Z, r, 'deposit', [Cl.uint(2000n * M)]);
  s.check('10k in the book', field(await s.offer(r), 'amount'), 10000n * M);
  const xm = await s.mia(X);
  await s.call('X withdraws all: 5k left drops under 10k', X, r, 'withdraw', [Cl.uint(10000000n * M)]);
  s.check('X got 5k', (await s.mia(X)) - xm, 5000n * M);
  s.check('5k cannot go back in the book', await s.offer(r), 'none');
  s.check('5k waits in the rung', await s.mia(r), 5000n * M);
  const ym = await s.mia(Y), zm = await s.mia(Z);
  await s.call('Y withdraws all', Y, r, 'withdraw', [Cl.uint(10000000n * M)]);
  await s.call('Z withdraws all', Z, r, 'withdraw', [Cl.uint(10000000n * M)]);
  s.check('Y got 3k', (await s.mia(Y)) - ym, near(3000n * M, 2n));
  s.check('Z got 2k', (await s.mia(Z)) - zm, near(2000n * M, 2n));
  s.check('rung empty', await s.mia(r), function z(v) { return v <= 2n; });

  const par = uint(await s.read(BOOK, '(get-par-scaled)'));
  const cheap = 100000n * M, cheapAsk = cheap * par / PS / 2n;
  for (const h of holders) {
    if (Number(uint(await s.read(BOOK, '(get-offer-count)'))) >= 40) break;
    await s.raw(h, BOOK, 'place-offer', [Cl.uint(cheap), Cl.uint(cheapAsk)]);
  }
  s.check('book full: 40 regular offers at 50% par', uint(await s.read(BOOK, '(get-offer-count)')), 40n);
  await s.call('a 41st regular offer at the same price -> u15003', holders[120], BOOK, 'place-offer', [Cl.uint(cheap), Cl.uint(cheapAsk)], '(err u15003)');
  const q = R[1000];
  await s.call('X deposits 1M into a rung while the book is full: accepted', X, q, 'deposit', [Cl.uint(ONE)]);
  s.check('rung at 90% par still enters the full book', field(await s.offer(q), 'amount'), ONE);
  s.check('nothing waits in the rung', await s.mia(q), 0n);
  const xm2 = await s.mia(X);
  await s.call('X withdraws all', X, q, 'withdraw', [Cl.uint(10000000n * M)]);
  s.check('X got its 1M back', (await s.mia(X)) - xm2, ONE);
  const r35 = R[3500];
  await s.call('Y deposits 1M into the 35% rung while full', Y, r35, 'deposit', [Cl.uint(ONE)]);
  s.check('35% rung enters too', field(await s.offer(r35), 'amount'), ONE);
  s.check('book = 40 regular + 1 rung (X withdrew the other)', uint(await s.read(BOOK, '(get-offer-count)')), 41n);
  s.done();
}
main().catch(s.fail);
