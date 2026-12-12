// Port of simulations/stxer-mia-rung.mjs (A = X, B = Y, C = Z).
import { test } from 'vitest';
import { readFileSync } from 'node:fs';
import { Cl } from '@stacks/transactions';
import { world, BASE, alloc, rungs, ask, field, uint, M, PS, BPS } from './world';

test('rungs: init, seats, dispatch, execute push, minimums, delay, fill order, claims, late joiner, withdraw', async function () {
  const w = await world();
  const { X: A, Y: B, Z: C, R, BOOK, VAULT, DISPATCH, check, call, read, mia, stx, offer } = w;
  const FAKE = w.deploy('mia-rung-fake-v1', readFileSync('tests/.build/activation/contracts/mia-rung-250-v1.clar', 'utf8'));

  w.initAll();
  call('init twice -> u7002', C, R[250], 'initialize', [Cl.uint(250)], '(err u7002)');
  call('wrong bps for name -> u7009', C, FAKE, 'initialize', [Cl.uint(250)], '(err u7009)');
  check('book seats the 10 rungs', BPS.map(function r(x) { return read(BOOK, 'is-rung', [Cl.principal(R[x])]); }).join(), Array(10).fill('true').join());
  check('a clone is not seated', read(BOOK, 'is-rung', [Cl.principal(FAKE)]), 'false');

  const a0 = mia(A), b0 = mia(B);
  call('A dispatches 4M: 2M@2.5% 1M@5% 1M@15%', A, DISPATCH, 'deposit', [Cl.uint(4000000n * M), alloc([[R[250], 2000000n * M], [R[500], 1000000n * M], [R[1500], 1000000n * M]])], '(ok u4000000000000)');
  call('B deposits 3M@2.5%', B, R[250], 'deposit', [Cl.uint(3000000n * M)]);
  check('A spent 4M', a0 - mia(A), 4000000n * M);
  check('MIA waits in the 2.5% rung before par', mia(R[250]), 5000000n * M);
  call('push before par places nothing', C, DISPATCH, 'push', [rungs([R[250], R[500], R[1500]])], '(ok u0)');
  call('clone rung -> u29104', C, DISPATCH, 'push', [rungs([FAKE])], '(err u29104)');
  call('same rung twice -> u29105', C, DISPATCH, 'push', [rungs([R[250], R[250]])], '(err u29105)');
  call('over 10M in one rung -> u7017', C, R[250], 'deposit', [Cl.uint(5000001n * M)], '(err u7017)');

  w.executeVia(w.PROPOSAL);
  check('vault is an extension', read(BASE, 'is-extension', [Cl.principal(VAULT)]), 'true');
  const par = w.par();
  check('par set', par > 0n, true);
  check('proposal set regular min-deposit to 100k MIA', field(read(BOOK, 'get-info'), 'min-deposit'), 100000n * M);
  const o250 = offer(R[250]), o500 = offer(R[500]), o1500 = offer(R[1500]);
  check('2.5% rung placed 5M at 97.5% par', `${field(o250, 'amount')}/${field(o250, 'ustx')}`, `${5000000n * M}/${ask(5000000n * M, par, 250)}`);
  check('5% rung placed 1M at 95% par', field(o500, 'ustx'), ask(1000000n * M, par, 500));
  check('15% rung placed 1M at 85% par', field(o1500, 'ustx'), ask(1000000n * M, par, 1500));
  check('empty rung not placed', offer(R[750]), 'none');
  check('2.5% rung holds nothing outside the book', mia(R[250]), 0n);

  call('regular offer of 50k -> u15005', C, BOOK, 'place-offer', [Cl.uint(50000n * M), Cl.uint(50000n * M * par / PS)], '(err u15005)');
  call('bundler offers 1M at par', C, BOOK, 'place-offer', [Cl.uint(1000000n * M), Cl.uint(1000000n * M * par / PS)]);
  const ask250 = field(o250, 'ustx')!, ask500 = field(o500, 'ustx')!, ask1500 = field(o1500, 'ustx')!;
  const budget = ask1500 + ask500 + ask250 / 2n;
  w.sendStx(budget, BOOK);
  call('cross before three days -> u15014', C, BOOK, 'cross-book', [], '(err u15014)');
  w.advance(1008);
  const c1 = mia(C);
  call('cross after three days', C, BOOK, 'cross-book');
  w.sendStx(M, BOOK);
  call('second cross at once -> u15013', C, BOOK, 'cross-book', [], '(err u15013)');
  check('bundler at par got nothing', mia(C), c1);
  check('15% rung filled', offer(R[1500]), 'none');
  check('5% rung filled', offer(R[500]), 'none');
  const left = field(offer(R[250]), 'amount')!;
  check('2.5% rung half filled', left > 2400000n * M && left < 2600000n * M, true);

  const half = budget - ask1500 - ask500;
  const aS0 = stx(A);
  call('A claims across 3 rungs', A, DISPATCH, 'claim', [rungs([R[250], R[500], R[1500]])]);
  check('A STX = 15% + 5% fills + 2/5 of the 2.5% fill', stx(A) - aS0, function n(d: bigint) { const e = ask1500 + ask500 + half * 2n / 5n; return d <= e && d >= e - 5n; });

  call('C joins the half-filled 2.5% rung with 1M', C, R[250], 'deposit', [Cl.uint(1000000n * M)]);
  check('2.5% offer grew by 1M and repriced', `${field(offer(R[250]), 'amount')}/${field(offer(R[250]), 'ustx')}`, `${left + 1000000n * M}/${ask(left + 1000000n * M, par, 250)}`);
  const cM0 = mia(C), cS0 = stx(C);
  call('C withdraws everything', C, DISPATCH, 'withdraw', [alloc([[R[250], 2000000n * M]])]);
  check('C gets back its 1M, not a share of old fills', mia(C) - cM0, function n(d: bigint) { return d <= 1000000n * M && d >= 1000000n * M - 2n; });
  check('C got no STX from fills before it joined', stx(C) - cS0, 0n);
  check('withdraw put the rest straight back in the book', field(offer(R[250]), 'amount'), left);

  const aM0 = mia(A);
  call('sold-out rung: A has no position left -> u7006', A, R[500], 'withdraw', [Cl.uint(M)], '(err u7006)');
  call('A withdraws all from the 2.5% rung', A, DISPATCH, 'withdraw', [alloc([[R[250], 10000000n * M]])]);
  check('A got about 2/5 of the unfilled 2.5% MIA', mia(A) - aM0, function n(d: bigint) { const e = left * 2n / 5n; return d <= e + 2n && d >= e - 2n; });
  call('B withdraws all', B, DISPATCH, 'withdraw', [alloc([[R[250], 10000000n * M]])]);
  for (const r of [R[250], R[500], R[1500]]) {
    const n = r.split('.')[1];
    check(`${n} MIA dust <= 2`, mia(r), function z(v: bigint) { return v <= 2n; });
    check(`${n} offer gone`, offer(r), 'none');
  }
  check('A+B MIA = start - burned', mia(A) + mia(B), function n(v: bigint) { const e = a0 + b0 - (7000000n * M - left); return v <= e && v >= e - 5n; });
  call('C cancels bundler offer', C, BOOK, 'cancel-offer');
  check('book empty', uint(read(BOOK, 'get-offer-count')), 0n);
  console.info(`mia-rung: ${w.count()} checks passed`);
});
