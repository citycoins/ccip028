// Port of simulations/stxer-mia-rung-paused.mjs: the book is paused and
// unpaused by two proposals, each executed by three approvers.
import { test } from 'vitest';
import { Cl } from '@stacks/transactions';
import { world, simProposal, field, near, M, ONE } from './world';

test('rung deposits and withdrawals while the book is paused', async function () {
  const w = await world([
    ['sim-pause-book', simProposal('(try! (contract-call? .ccd015-redemption-book-mia-stx set-paused true))')],
    ['sim-unpause-book', simProposal('(try! (contract-call? .ccd015-redemption-book-mia-stx set-paused false))')],
  ]);
  const [PAUSE, UNPAUSE] = w.deployed;
  const { X, Y, R, BOOK, check, call, read, mia, offer } = w;
  w.initAll();
  w.executeVia(w.PROPOSAL);
  const r = R[1000];
  call('X deposits 1M', X, r, 'deposit', [Cl.uint(ONE)]);
  check('1M in the book', field(offer(r), 'amount'), ONE);

  w.executeVia(PAUSE);
  check('book paused', read(BOOK, 'get-info'), function p(v: string) { return v.includes('(paused true)'); });
  call('Y deposits 1M while paused: accepted', Y, r, 'deposit', [Cl.uint(ONE)]);
  check('offer unchanged at 1M', field(offer(r), 'amount'), ONE);
  check('Y MIA waits in the rung', mia(r), ONE);
  call('push while paused places nothing', X, r, 'push', [], '(ok false)');
  w.advance(1008);
  call('cross while paused -> u15007', X, BOOK, 'cross-book', [], function e(v: string) { return v === '(err u15007)' || v === '(err u15010)'; });
  const xm = mia(X);
  call('X withdraws 500k while paused', X, r, 'withdraw', [Cl.uint(500000n * M)]);
  check('X got 500k', mia(X) - xm, 500000n * M);
  check('paid from MIA waiting in the rung: offer untouched', field(offer(r), 'amount'), ONE);
  check('500k still waits in the rung', mia(r), 500000n * M);
  const ym1 = mia(Y);
  call('Y withdraws 800k: more than waits, so 300k comes off the offer while paused', Y, r, 'withdraw', [Cl.uint(800000n * M)]);
  check('Y got 800k', mia(Y) - ym1, 800000n * M);
  check('offer reduced, 700k stays seated (bounty mxo4ye11 F)', field(offer(r), 'amount'), 700000n * M);
  check('nothing waits in the rung', mia(r), 0n);

  w.executeVia(UNPAUSE);
  call('anyone pushes after unpause: reprice only', X, r, 'push', [], '(ok false)');
  check('700k back in the book', field(offer(r), 'amount'), 700000n * M);
  const ym = mia(Y), xm2 = mia(X);
  call('Y withdraws all', Y, r, 'withdraw', [Cl.uint(10000000n * M)]);
  call('X withdraws all', X, r, 'withdraw', [Cl.uint(10000000n * M)]);
  check('Y got its last 200k', mia(Y) - ym, near(200000n * M, 2n));
  check('X got its last 500k', mia(X) - xm2, near(500000n * M, 2n));
  check('rung empty', mia(r), function z(v: bigint) { return v <= 2n; });
  console.info(`paused: ${w.count()} checks passed`);
});
