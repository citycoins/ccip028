import { Cl } from '@stacks/transactions';
import { makeSim, simProposal, X, Y, D, BOOK, PROPOSAL, R, ONE, M, near, field } from './_mia-rung-setup.mjs';

const s = makeSim('mia-rung-paused');
const PAUSE = `${D}.sim-pause-book`, UNPAUSE = `${D}.sim-unpause-book`;

async function main() {
  await s.setup([
    ['sim-pause-book', simProposal('(try! (contract-call? .ccd015-redemption-book-mia-stx set-paused true))')],
    ['sim-unpause-book', simProposal('(try! (contract-call? .ccd015-redemption-book-mia-stx set-paused false))')],
  ]);
  await s.initAll();
  await s.executeVia(PROPOSAL);
  const r = R[1000];
  await s.call('X deposits 1M', X, r, 'deposit', [Cl.uint(ONE)]);
  s.check('1M in the book', field(await s.offer(r), 'amount'), ONE);

  await s.executeVia(PAUSE);
  s.check('book paused', await s.read(BOOK, '(get-info)'), function p(v) { return v.includes('(paused true)'); });
  await s.call('Y deposits 1M while paused: accepted', Y, r, 'deposit', [Cl.uint(ONE)]);
  s.check('offer unchanged at 1M', field(await s.offer(r), 'amount'), ONE);
  s.check('Y MIA waits in the rung', await s.mia(r), ONE);
  await s.call('push while paused places nothing', X, r, 'push', [], '(ok false)');
  await s.advance(1008);
  await s.call('cross while paused -> u15007', X, BOOK, 'cross-book', [], function e(v) { return v === '(err u15007)' || v === '(err u15010)'; });
  const xm = await s.mia(X);
  await s.call('X withdraws 500k while paused', X, r, 'withdraw', [Cl.uint(500000n * M)]);
  s.check('X got 500k', (await s.mia(X)) - xm, 500000n * M);
  s.check('paid from MIA waiting in the rung: offer untouched', field(await s.offer(r), 'amount'), ONE);
  s.check('500k still waits in the rung', await s.mia(r), 500000n * M);
  const ym1 = await s.mia(Y);
  await s.call('Y withdraws 800k: more than waits, so the offer is cancelled while paused', Y, r, 'withdraw', [Cl.uint(800000n * M)]);
  s.check('Y got 800k', (await s.mia(Y)) - ym1, 800000n * M);
  s.check('offer cancelled, cannot re-place while paused', await s.offer(r), 'none');
  s.check('rest waits in the rung', await s.mia(r), 700000n * M);

  await s.executeVia(UNPAUSE);
  await s.call('anyone pushes after unpause', X, r, 'push', [], '(ok true)');
  s.check('700k back in the book', field(await s.offer(r), 'amount'), 700000n * M);
  const ym = await s.mia(Y), xm2 = await s.mia(X);
  await s.call('Y withdraws all', Y, r, 'withdraw', [Cl.uint(10000000n * M)]);
  await s.call('X withdraws all', X, r, 'withdraw', [Cl.uint(10000000n * M)]);
  s.check('Y got its last 200k', (await s.mia(Y)) - ym, near(200000n * M, 2n));
  s.check('X got its last 500k', (await s.mia(X)) - xm2, near(500000n * M, 2n));
  s.check('rung empty', await s.mia(r), function z(v) { return v <= 2n; });
  s.done();
}
main().catch(s.fail);
