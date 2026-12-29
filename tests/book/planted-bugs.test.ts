import { test } from 'vitest';
import assert from 'node:assert/strict';
import { Cl, cvToString } from '@stacks/transactions';
import { B, M, MIA, STX, err, ok, u, world } from '../lib/book-world.ts';

// Swarm sw_796r3y5q (gaps found by Valiant Dune, Charged Basilisk and Platinum
// Castle). The book is right in all of these, but with the bug that each test names,
// all the tests written before still passed. Runs on the build with the production
// dust limits (project `book-real`).

const MIN = 10_000n * MIA;
const EPOCH = 1008n, FREEZE = 144n, NOTICE = 288n;
const TREASURY = 'ST3NBRSFKX28FQ2ZJ1MAKX58HKHSDGNV5N7R21XCP'; // backs par, as the faucet does here
type World = Awaited<ReturnType<typeof world>>;

const now = (w: World) => BigInt(w.sim.burnBlockHeight);
const mineTo = (w: World, height: bigint) => {
  assert.ok(height >= now(w), `block ${height} is still ahead`);
  if (height > now(w)) w.sim.mineEmptyBurnBlocks(Number(height - now(w)));
};
const frozen = (w: World) => cvToString(w.sim.callReadOnlyFn(B, 'is-frozen', [], w.admin).result) === 'true';

// The bug: every `update-par` starts the week again, not just the first one. A
// weekly refresh would then put off every clear, and sellers would never be paid.
test('a new par moves neither the close nor the epoch, at any time of the week', async () => {
  const w = await world();
  const [alice] = w.wallets;
  w.deposit(alice, 20, MIN);
  const [close, epoch] = [w.v('closes-at'), w.v('epoch')];
  for (const height of [now(w) + 1n, close - FREEZE - 1n, close - FREEZE, close - 1n, close, close + 10n]) {
    mineTo(w, height);
    // more STX behind MIA, so the refresh does set another par
    const par = w.v('par-scaled');
    ok(w.sim.transferSTX(M, TREASURY, w.admin));
    w.gov('update-par');
    assert.ok(w.v('par-scaled') > par, `block ${height - close} from the close: par is new`);
    assert.equal(w.v('closes-at'), close, `block ${height - close} from the close: same close`);
    assert.equal(w.v('epoch'), epoch);
    assert.equal(frozen(w), height >= close - FREEZE);
  }
  // so the clear comes when it was due, and pays
  w.fundTo(w.cost(MIN, 20));
  ok(w.call('clear'));
  assert.equal(w.claim(alice), MIN * w.price(20) / 100_000_000n);
});

// The bug: the next close counts from the old close, not from the block of the
// clear. After a late clear the new week is short, or over before it began.
test('a late clear still gives sellers a whole new week', async () => {
  const w = await world();
  const [alice] = w.wallets;
  w.deposit(alice, 20, 10n * MIN);
  for (const late of [0n, 1n, EPOCH - FREEZE, EPOCH, 3n * EPOCH]) {
    mineTo(w, w.v('closes-at') + late);
    w.clear(w.cost(MIN, 20));
    assert.equal(w.v('closes-at'), now(w) + EPOCH, `${late} blocks late`);
    // whoever was locked in by the freeze can leave now
    assert.equal(frozen(w), false, `${late} blocks late: no freeze`);
    ok(w.call('withdraw', [u(MIN)], alice));
    err(w.call('clear'), 15032);
  }
  w.check();
});

// The bug: pausing moves the close too, not just the end of a pause.
test('a pause leaves the close alone, and only the end of the pause can move it', async () => {
  const w = await world();
  const pause = (on: boolean) => w.gov('set-paused', [Cl.bool(on)]);
  for (const left of [NOTICE + 1n, NOTICE - 1n, FREEZE, 1n, 0n, -10n]) {
    const close = w.v('closes-at');
    mineTo(w, close - left);
    pause(true);
    assert.equal(w.v('closes-at'), close, `paused ${left} blocks before the close`);
    assert.equal(frozen(w), left <= FREEZE);
    // pausing again changes nothing either
    w.sim.mineEmptyBurnBlocks(1);
    pause(true);
    assert.equal(w.v('closes-at'), close, `paused again after ${left}`);
    pause(false);
    const notice = now(w) + NOTICE;
    assert.equal(w.v('closes-at'), close > notice ? close : notice, `unpaused after ${left}`);
    assert.equal(frozen(w), false);
  }
});

// The bug: the minimum is checked only for a first deposit. A position under the
// minimum could then be topped up by 1 micro-MIA and stay under it.
test('a top-up has to bring the whole position to the minimum', async () => {
  const w = await world();
  const [alice, bob] = w.wallets;
  const topUp = (who: string, amount: bigint) => w.call('deposit', [u(20), u(amount)], who);
  const refused = (who: string, amount: bigint) => {
    const state = () => [w.position(who), w.pool(20), w.stx(who), w.mia(who), w.v('owed-ustx')];
    const before = state();
    err(topUp(who, amount), 15005);
    assert.deepEqual(state(), before, 'a refused top-up changes nothing');
  };

  // a fill leaves alice with less than the minimum
  w.deposit(alice, 20, MIN);
  w.clear(w.cost(MIN / 2n, 20));
  const { mia, ustx } = w.replay(alice)!;
  assert.ok(mia > 0n && mia < MIN && ustx > 0n);
  refused(alice, 1n);
  refused(alice, MIN - mia - 1n);
  const had = w.stx(alice);
  assert.equal(ok(topUp(alice, MIN - mia)).value, MIN);
  assert.equal(w.stx(alice) - had, ustx, 'the top-up pays the STX earned so far');
  assert.equal(ok(topUp(alice, 1n)).value, MIN + 1n); // enough before, so any amount

  // the DAO raises the minimum above what bob has
  w.deposit(bob, 20, 2n * MIN);
  w.gov('set-min-deposit', [u(5n * MIN)]);
  refused(bob, 3n * MIN - 1n);
  assert.equal(ok(topUp(bob, 3n * MIN)).value, 5n * MIN);
  w.check();
});

// The bug: `claim-many` leaves out the last of 50 owners.
test('claim-many pays each of 50 owners what they earned, the first and the last too', async () => {
  const w = await world();
  const owners = Array.from({ length: 50 }, (_, i) => `${w.admin}.mock-book-seller-${i}`);
  // different amounts, so no two are owed the same
  owners.forEach((who, i) => ok(w.sim.callPublicFn(who, 'deposit', [u(i), u(MIN + BigInt(i) * MIA)], w.caller)));
  const claimMany = () => ok(w.call('claim-many', [Cl.list(owners.map((who) => Cl.principal(who)))])).value as bigint;

  w.clear(2n * w.cost(50n * M, 0)); // buys everything
  const earned = owners.map((who) => w.replay(who)!.ustx);
  assert.equal(new Set(earned).size, 50);
  const had = owners.map(w.stx);
  const paid = claimMany();
  owners.forEach((who, i) => {
    assert.equal(w.stx(who) - had[i], earned[i], `owner ${i + 1} of 50`);
    assert.equal(w.position(who), null, `owner ${i + 1} of 50 is sold out and paid`);
  });
  assert.equal(paid, earned.reduce((a, b) => a + b, 0n));
  assert.ok(w.v('owed-ustx') < 50n, 'only rounding is left');
  assert.equal(claimMany(), 0n);
});
