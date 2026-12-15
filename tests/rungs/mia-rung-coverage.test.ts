// Rung paths the ported sims never reached: guards, get-position, claims from
// a closed round with several members (epoch-reserve bookkeeping), withdraw
// on a closed round, and a push capped at the book's 10M max.
import { test } from 'vitest';
import { readFileSync } from 'fs';
import { Cl } from '@stacks/transactions';
import { world, ask, field, near, rungs, M, ONE, DIRECT } from './world';

test('coverage 1: guards and get-position', async function () {
  const w = await world();
  const { X, R, check, call, read } = w;
  call('sync before initialize -> u7003', X, R[250], 'sync', [], '(err u7003)');
  call('push before initialize -> u7003', X, R[250], 'push', [], '(err u7003)');
  call('deposit before initialize -> u7003', X, R[250], 'deposit', [Cl.uint(ONE)], '(err u7003)');
  call('initialize with bps >= 10000 -> u7010', X, R[250], 'initialize', [Cl.uint(10000)], '(err u7010)');
  call('initialize with a bps the name does not carry -> u7009', X, R[250], 'initialize', [Cl.uint(500)], '(err u7009)');
  w.initAll();
  check('spread of the 2.5% rung', read(R[250], 'get-spread-bps'), 'u250');
  call('claim with no position -> u7006', X, R[250], 'claim', [], '(err u7006)');
  check('no position reads as zero', read(R[250], 'get-position', [Cl.principal(X)]), '(tuple (mia u0) (shares u0) (stx u0))');
  call('X deposits 1M before execute', X, R[250], 'deposit', [Cl.uint(ONE)]);
  call('withdraw of 0 -> u7004', X, R[250], 'withdraw', [Cl.uint(0)], '(err u7004)');
  check('epoch-payout of a round that never closed passes its inputs through', read(R[250], 'epoch-payout', [Cl.uint(99), Cl.uint(7), Cl.uint(9)]), '(tuple (input u7) (proceeds u9))');
  call('dispatch: total of 0 -> u29102', X, w.DISPATCH, 'deposit', [Cl.uint(0), Cl.list([])], '(err u29102)');
  check('sole member reads its 1M', field(read(R[250], 'get-position', [Cl.principal(X)]), 'mia'), ONE);
  console.info(`coverage 1: ${w.count()} checks passed`);
});

test('coverage 2: three members claim from a closed round with a leftover reserve', async function () {
  const w = await world();
  const { X, Y, Z, EXTRA, R, check, call, read, mia, stx, offer } = w;
  w.initAll();
  w.executeVia(w.PROPOSAL);
  const par = w.par();
  w.advance(1008);
  const r = R[2000];
  for (const who of [X, Y, Z]) call(`${who.slice(0, 6)} deposits 1M`, who, r, 'deposit', [Cl.uint(ONE)]);
  check('X reads a third of the pooled MIA', field(read(r, 'get-position', [Cl.principal(X)]), 'mia'), near(ONE, 2n));
  const total = 3n * ONE;
  check('offer = 3M', field(offer(r), 'amount'), total);
  // fill all but 2 MIA: a rung keeps the remainder seated (bounty mxjgk5iw);
  // 2 MIA out of 3M is below the sold-out line, so the next sync closes the
  // round and roll-tail pulls the remainder back off the book
  const fuel = ask(total, par, 2000) - ask(2n * M, par, 2000);
  w.fill('fill all but 2 MIA', fuel);
  check('remainder stays seated', field(offer(r), 'amount'), near(2n * M, M / 10n));
  call('sync closes the round', X, r, 'sync');
  check('roll-tail pulled the remainder off the book', offer(r), 'none');
  const left = mia(r);
  check('~2 MIA back in the rung', left, near(2n * M, M / 10n));
  const s0 = [X, Y, Z].map(stx), m0 = [X, Y, Z].map(mia);
  call('a new member opens round 1', EXTRA[0], r, 'deposit', [Cl.uint(ONE)], function e(v: string) { return v.includes('(epoch u1)'); });
  const px = read(r, 'get-position', [Cl.principal(X)]);
  check('X position reads its closed-round STX', field(px, 'stx'), near(fuel / 3n, 3n));
  call('X claims (3 left -> 2)', X, r, 'claim');
  call('Y claims (2 left -> 1)', Y, r, 'claim');
  const pz = read(r, 'get-position', [Cl.principal(Z)]);
  call('Z withdraws: a closed round settles and ends the position', Z, r, 'withdraw', [Cl.uint(ONE)], function e(v: string) { return v.startsWith('(ok (tuple (mia u') && !v.includes('(err'); });
  check('Z position read matched what it got (last claimer takes the rest)', mia(Z) - m0[2], field(pz, 'mia'));
  call('Z has no position left -> u7006', Z, r, 'claim', [], '(err u7006)');
  const gotStx = [X, Y, Z].reduce(function s(a, who, i) { return a + stx(who) - s0[i]; }, 0n);
  const gotMia = [X, Y, Z].reduce(function s(a, who, i) { return a + mia(who) - m0[i]; }, 0n);
  check('the 3 members got all the fill STX', gotStx, near(fuel, 3n));
  check('the 3 members got all the leftover MIA', gotMia, left);
  for (const who of [X, Y, Z]) check(`${who.slice(0, 6)} share of STX is a third`, stx(who) - s0[[X, Y, Z].indexOf(who)], near(fuel / 3n, 3n));
  check('round 1 holds only the new 1M', field(offer(r), 'amount'), ONE);
  call('the new member withdraws its 1M', EXTRA[0], r, 'withdraw', [Cl.uint(ONE)]);
  check('rung empty', mia(r), function z(v: bigint) { return v <= 2n; });
  console.info(`coverage 2: ${w.count()} checks passed`);
});

test('coverage 3: MIA sent to a full rung before execute waits; the push stops at 10M', async function () {
  const w = await world();
  const { X, Y, R, check, call, mia, offer, sim } = w;
  w.initAll();
  const r = R[3750];
  call('X fills the 37.5% rung to 10M', X, r, 'deposit', [Cl.uint(10_000_000n * M)]);
  check('Y sends 1 MIA straight to the rung', sim.callPublicFn('mock-mia', 'transfer', [Cl.uint(M), Cl.principal(Y), Cl.principal(r), Cl.none()], Y).result.type, 'ok');
  w.executeVia(w.PROPOSAL);
  check('the offer stops at the 10M max', field(offer(r), 'amount'), 10_000_000n * M);
  check('the extra 1 MIA waits in the rung', mia(r), M);
  const x0 = mia(X);
  call('X withdraws all', X, r, 'withdraw', [Cl.uint(20_000_000n * M)]);
  check('X gets 10M plus the gift', mia(X) - x0, 10_000_000n * M + M);
  console.info(`coverage 3: ${w.count()} checks passed`);
});

test('coverage 4: dispatch push skips empty and uninitialized rungs; the proposal guards', async function () {
  const w = await world();
  const { X, R, call, check } = w;
  w.initAll([3750]);
  call('proposal called directly -> u28000', X, w.PROPOSAL, 'execute', [Cl.principal(X)], '(err u28000)');
  w.executeVia(w.PROPOSAL);
  call('X joins the 5% rung', X, R[500], 'deposit', [Cl.uint(ONE)]);
  call('dispatch push: a pure reprice, an empty rung and an uninitialized one all count 0', X, w.DISPATCH, 'push', [rungs([R[500], R[250], R[3750]])], '(ok u0)');
  check('MIA sent straight to the 5% rung', w.sim.callPublicFn('mock-mia', 'transfer', [Cl.uint(20_000n * M), Cl.principal(X), Cl.principal(R[500]), Cl.none()], X).result.type, 'ok');
  call('dispatch push: the 5% rung places the gift, counts 1', X, w.DISPATCH, 'push', [rungs([R[500], R[250]])], '(ok u1)');
  check('the 5% offer grew by the gift', field(w.offer(R[500]), 'amount'), ONE + 20_000n * M);
  // a second copy of the proposal cannot run once par is set
  const copy = w.deploy('ccip028-copy', readFileSync('tests/.build/activation/contracts/ccip028-activate-mia-fair-redemption.clar', 'utf8'));
  const results = w.APPROVERS.slice(0, 3).map(function s(a) { return w.raw(a, DIRECT, 'direct-execute', [Cl.principal(copy)]); });
  check('the third signal runs the copy and it fails with u28001', results[2], function e(v: string) { return v.includes('u28001'); });
  console.info(`coverage 4: ${w.count()} checks passed`);
});
