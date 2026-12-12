// Port of simulations/stxer-mia-rung-edges.mjs. Each section starts from a
// fresh world; in the sim they ran in one fork, one after the other.
import { test } from 'vitest';
import { Cl } from '@stacks/transactions';
import { world, alloc, ask, field, near, ok, uint, M, PS, ONE } from './world';

test('edges 1: dispatch and rung guards', async function () {
  const w = await world();
  const { X, R, BOOK, DISPATCH, call } = w;
  w.initAll();
  call('dispatch: empty list -> u29101', X, DISPATCH, 'deposit', [Cl.uint(M), Cl.list([])], '(err u29101)');
  call('dispatch: sum < total -> u29102', X, DISPATCH, 'deposit', [Cl.uint(3n * M), alloc([[R[250], M]])], '(err u29102)');
  call('dispatch: sum > total -> u29102', X, DISPATCH, 'deposit', [Cl.uint(M), alloc([[R[250], M], [R[500], M]])], '(err u29102)');
  call('dispatch: zero allocation -> u29103', X, DISPATCH, 'deposit', [Cl.uint(M), alloc([[R[250], M], [R[500], 0n]])], '(err u29103)');
  call('dispatch: non-rung (the book) is refused', X, DISPATCH, 'deposit', [Cl.uint(M), alloc([[BOOK, M]])], function e(v: string) { return v !== '(ok u1000000)'; });
  call('dispatch: duplicate -> u29105', X, DISPATCH, 'deposit', [Cl.uint(2n * M), alloc([[R[250], M], [R[250], M]])], '(err u29105)');
  call('dispatch: withdraw with no position -> u7006', X, DISPATCH, 'withdraw', [alloc([[R[250], M]])], '(err u7006)');
  call('rung: deposit below MIN_DEPOSIT (1k MIA) -> u7005', X, R[250], 'deposit', [Cl.uint(1000n * M - 1n)], '(err u7005)');
  w.executeVia(w.PROPOSAL);
  console.info(`edges 1: ${w.count()} checks passed`);
});

test('edges 2: three members at different fill levels', async function () {
  const w = await world();
  const { X, Y, Z, R, check, call, mia, stx, offer } = w;
  w.initAll();
  w.executeVia(w.PROPOSAL);
  const par = w.par();
  w.advance(1008);
  const r10 = R[1000], one = ONE;
  call('X joins 10% rung with 1M', X, r10, 'deposit', [Cl.uint(one)]);
  check('10% rung placed 1M after par', field(offer(r10), 'amount'), one);
  const x0 = stx(X);
  w.fill('fill 1 (half of X)', ask(one, par, 1000) / 2n);
  check('10% rung half filled', field(offer(r10), 'amount'), near(one / 2n, 2n * M));
  call('Y joins with 1M after fill 1', Y, r10, 'deposit', [Cl.uint(one)]);
  const before2 = field(offer(r10), 'amount')!;
  check('offer = X rest + Y', before2, near(one / 2n + one, 2n * M));
  const fill2 = ask(before2, par, 1000) / 2n;
  w.fill('fill 2 (half of X rest + Y)', fill2);
  call('Z joins with 1M after fill 2', Z, r10, 'deposit', [Cl.uint(one)]);
  const x1 = mia(X), y1 = mia(Y), z1 = mia(Z), ys = stx(Y), zs = stx(Z);
  call('X withdraws all', X, r10, 'withdraw', [Cl.uint(10000000n * M)]);
  call('Y withdraws all', Y, r10, 'withdraw', [Cl.uint(10000000n * M)]);
  call('Z withdraws all', Z, r10, 'withdraw', [Cl.uint(10000000n * M)]);
  check('X gets 1/4 of its 1M back as MIA', mia(X) - x1, near(one / 4n, 1n * M));
  check('Y gets 1/2 of its 1M back as MIA', mia(Y) - y1, near(one / 2n, 1n * M));
  check('Z gets its full 1M back', mia(Z) - z1, near(one, 2n));
  check('X STX = fill 1 + 1/3 of fill 2', stx(X) - x0, near(ask(one, par, 1000) / 2n + fill2 / 3n, 2000000n));
  check('Y STX = 2/3 of fill 2', stx(Y) - ys, near(fill2 * 2n / 3n, 2000000n));
  check('Z STX = 0', stx(Z) - zs, 0n);
  check('10% rung empty', mia(r10), function z(v: bigint) { return v <= 2n; });
  console.info(`edges 2: ${w.count()} checks passed`);
});

test('edges 3: sell-out, then a fresh round', async function () {
  const w = await world();
  const { X, Y, R, check, call, mia, stx, offer } = w;
  w.initAll();
  w.executeVia(w.PROPOSAL);
  const par = w.par();
  w.advance(1008);
  const r20 = R[2000];
  call('X joins 20% rung with 1M', X, r20, 'deposit', [Cl.uint(ONE)]);
  const xs20 = stx(X);
  w.fill('fill 20% rung completely', ask(ONE, par, 2000));
  check('20% rung sold out', offer(r20), 'none');
  call('Y deposits into the sold-out rung: new round', Y, r20, 'deposit', [Cl.uint(ONE)], function e(v: string) { return v.includes('(epoch u1)'); });
  check('new round placed 1M', field(offer(r20), 'amount'), ONE);
  call('X claims the old round', X, r20, 'claim', [], ok);
  check('X STX from the sold-out round', stx(X) - xs20, near(ask(ONE, par, 2000), 10n));
  call('X has no position left -> u7006', X, r20, 'withdraw', [Cl.uint(M)], '(err u7006)');
  const y20 = mia(Y);
  call('Y withdraws its round', Y, r20, 'withdraw', [Cl.uint(10000000n * M)]);
  check('Y gets its full 1M, none of X old fills', mia(Y) - y20, near(ONE, 2n));
  console.info(`edges 3: ${w.count()} checks passed`);
});

test('edges 4: full book (10 slots reserved for rungs), a seated rung is never evicted', async function () {
  const w = await world();
  const { X, Y, R, BOOK, SELLERS, D, check, call, raw, read, offer } = w;
  w.initAll();
  w.executeVia(w.PROPOSAL);
  const par = w.par();
  const r25 = R[250];
  call('X joins 2.5% rung with 1M', X, r25, 'deposit', [Cl.uint(ONE)]);
  const cheap = 100000n * M, cheapAsk = cheap * par / PS / 2n;
  for (const s of SELLERS) w.mint(s, 200000n * M);
  let placed = 0;
  for (const s of SELLERS) {
    if (Number(w.offers()) >= 41) break;
    if (ok(raw(D, s, 'place', [Cl.uint(cheap), Cl.uint(cheapAsk)]))) placed++;
  }
  check('book full: rung + 40 regular offers at 50% par', w.offers(), 41n);
  const newcomer = SELLERS[placed + 5];
  call('regular offer cheaper than the rung but not than the worst regular -> u15003', D, newcomer, 'place', [Cl.uint(cheap), Cl.uint(cheapAsk * 9n / 5n)], '(err u15003)');
  call('regular offer at 40% par evicts a regular, not the rung', D, newcomer, 'place', [Cl.uint(cheap), Cl.uint(cheap * par / PS * 2n / 5n)]);
  check('rung still in the full book', field(offer(r25), 'amount'), ONE);
  check('book still rung + 40', w.offers(), 41n);
  call('Y fills the 5% rung into the full book', Y, R[500], 'deposit', [Cl.uint(ONE)]);
  check('a rung priced worse than every regular still gets in', field(offer(R[500]), 'amount'), ONE);
  check('book = 2 rungs + 40 regular', uint(read(BOOK, 'get-offer-count')), 42n);
  check('newcomer in the book', field(offer(newcomer), 'amount'), cheap);
  console.info(`edges 4: ${w.count()} checks passed`);
});
