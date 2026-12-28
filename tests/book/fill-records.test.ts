import { test } from 'vitest';
import { fileURLToPath } from 'node:url';
import { dirname, resolve } from 'node:path';
import assert from 'node:assert/strict';
import { initSimnet } from '@stacks/clarinet-sdk';
import { Cl, cvToString } from '@stacks/transactions';

// The accounting itself: one record per fill of a pool, applied to each position
// in order. The book runs with its production dust limits (tests/book/build.py).
const manifest = resolve(dirname(fileURLToPath(import.meta.url)), '../.build/book-real/Clarinet.toml');
const B = 'ccd015-redemption-book-mia-stx';
const PS = 100_000_000n, MIA = 1_000_000n, STX = 1_000_000n;
const u = Cl.uint;
const ok = (receipt: any) => {
  assert.equal(receipt.result.type, 'ok', cvToString(receipt.result));
  return receipt.result.value;
};
const err = (receipt: any, code: number) => assert.equal(cvToString(receipt.result), `(err u${code})`);

async function world() {
  const sim = await initSimnet(manifest, true, { trackCoverage: false, trackCosts: false });
  const accounts = sim.getAccounts();
  const admin = accounts.get('deployer')!;
  const wallets = [1, 2, 3, 4, 5, 6].map((i) => accounts.get(`wallet_${i}`)!);
  const caller = accounts.get('wallet_7')!;
  const book = `${admin}.${B}`;
  const call = (fn: string, args: any[] = [], sender = caller) => sim.callPublicFn(B, fn, args, sender);
  const gov = (fn: string, args: any[] = []) => ok(sim.callPublicFn('mock-book-extension', fn, args, admin));
  const read = (fn: string, args: any[] = []) => sim.callReadOnlyFn(B, fn, args, admin).result as any;
  const num = (key: string) => read('get-info').value[key].value as bigint;
  const stx = (who: string) => sim.getAssetsMap().get('STX')?.get(who) ?? 0n;
  const uints = (v: any, keys: string[]) => Object.fromEntries(keys.map((k) => [k, v[k].value as bigint]));
  const pool = (t: number) => uints(read('get-pool', [u(t)]).value, ['mia', 'fills', 'sellers', 'owed', 'price-scaled']);
  const position = (who: string) => {
    const p = read('get-position', [Cl.principal(who)]);
    return p.type === 'none' ? null : uints(p.value.value, ['pool', 'mia', 'ustx', 'fills-left']);
  };
  const deposit = (who: string, t: number, amount: bigint) => call('deposit', [u(t), u(amount)], who);
  const fund = (ustx: bigint) => { if (ustx > 0n) ok(sim.transferSTX(ustx, book, admin)); };
  const clear = () => {
    const n = Number(num('closes-at') - BigInt(sim.burnBlockHeight));
    if (n > 0) sim.mineEmptyBurnBlocks(n);
    const r = ok(call('clear')).value;
    return { acquired: r.acquired.value as bigint, spent: r.spent.value as bigint };
  };
  // what a call pays `who`
  const paid = (who: string, run: () => any) => { const before = stx(who); ok(run()); return stx(who) - before; };
  // mainnet's par (204,249) and the activation's minimum deposit
  ok(sim.callPublicFn('mock-mia', 'transfer', [u(97_917_696_000n * MIA), Cl.principal(admin), Cl.principal(caller), Cl.none()], admin));
  ok(sim.callPublicFn('mock-base-dao', 'set-extension', [Cl.contractPrincipal(admin, 'mock-book-extension'), Cl.bool(true)], admin));
  gov('set-min-deposit', [u(10_000n * MIA)]);
  gov('update-par');
  gov('set-paused', [Cl.bool(false)]);
  return { sim, admin, caller, wallets, call, num, stx, pool, position, deposit, fund, clear, paid };
}

test('a seller who missed 55 fills is paid in two claims, exactly what a weekly claimer gets', async () => {
  const w = await world();
  const [away, weekly, bob] = w.wallets;
  const amount = 1_000_000n * MIA;
  for (const who of [away, weekly]) ok(w.deposit(who, 20, amount));
  let gotWeekly = 0n;
  for (let i = 0; i < 55; i++) {
    w.fund(2n * STX);
    w.clear();
    gotWeekly += w.paid(weekly, () => w.call('claim', [], weekly));
  }
  assert.equal(w.pool(20).fills, 55n);
  const first = w.position(away)!, upToDate = w.position(weekly)!;
  assert.equal(first['fills-left'], 5n);
  assert.equal(upToDate['fills-left'], 0n);

  // their MIA cannot change before all fills are applied; nothing moves
  const owed = w.num('owed-ustx');
  err(w.deposit(away, 20, 10_000n * MIA), 15037);
  err(w.call('withdraw', [u(first.mia)], away), 15037);
  err(w.call('move', [u(21)], away), 15037);
  assert.equal(w.num('owed-ustx'), owed);
  assert.deepEqual(w.position(away), first);

  // anyone can catch them up: the first 50 fills, then the last 5
  const pay1 = w.paid(away, () => w.call('claim-for', [Cl.principal(away)], bob));
  assert.equal(pay1, first.ustx);
  const second = w.position(away)!;
  assert.equal(second['fills-left'], 0n);
  assert.ok(second.mia < first.mia && second.ustx > 0n);
  const pay2 = w.paid(away, () => w.call('claim-many', [Cl.list([Cl.principal(away), Cl.principal(weekly)])], bob));
  assert.equal(pay2, second.ustx);
  assert.equal(pay1 + pay2, gotWeekly);
  assert.deepEqual({ ...w.position(away) }, { ...upToDate });
  assert.equal(w.position(away)!.mia, second.mia);

  // and now they can leave
  for (const who of [away, weekly]) ok(w.call('withdraw', [u(w.position(who)!.mia)], who));
  assert.deepEqual([w.pool(20).sellers, w.pool(20).mia, w.pool(20).owed, w.num('owed-ustx')], [0n, 0n, 0n, 0n]);
});

test('a sold-out seller who joins the same pool again starts at its next fill', async () => {
  const w = await world();
  const [alice, bob] = w.wallets;
  const amount = 100_000n * MIA, price = w.pool(30)['price-scaled'];
  const worth = (amount * price) / PS;
  ok(w.deposit(alice, 30, amount));
  w.fund(worth + 1n);
  assert.equal(w.clear().acquired, amount); // Alice is sold out and does not claim
  // 52 more fills of the pool, which are Bob's alone: more than one call applies,
  // but a sold-out position is done with them
  ok(w.deposit(bob, 30, 10n * amount));
  for (let i = 0; i < 52; i++) {
    w.fund(2n * STX);
    w.clear();
  }
  ok(w.call('claim', [], bob));
  const pool = w.pool(30), bobs = w.position(bob)!;
  assert.deepEqual(w.position(alice), { pool: 30n, mia: 0n, ustx: worth, 'fills-left': 0n });
  // her deposit pays the first sale, and the fills since then do not touch it
  assert.equal(w.paid(alice, () => w.deposit(alice, 30, amount)), worth);
  assert.deepEqual(w.position(alice), { pool: 30n, mia: amount, ustx: 0n, 'fills-left': 0n });
  assert.deepEqual(w.position(bob), bobs);
  assert.equal(w.pool(30).mia, pool.mia + amount);
  assert.equal(w.pool(30).fills, 53n);
});

test('the fill numbers go on after a pool was emptied', async () => {
  const w = await world();
  const [alice, bob] = w.wallets;
  const amount = 100_000n * MIA;
  ok(w.deposit(alice, 30, amount));
  w.fund(50n * STX);
  w.clear();
  ok(w.call('withdraw', [u(w.position(alice)!.mia)], alice));
  assert.deepEqual([w.pool(30).sellers, w.pool(30).fills], [0n, 1n]);
  ok(w.deposit(bob, 30, amount));
  assert.deepEqual(w.position(bob), { pool: 30n, mia: amount, ustx: 0n, 'fills-left': 0n });
  w.fund(50n * STX);
  const { acquired, spent } = w.clear();
  assert.deepEqual(w.position(bob), { pool: 30n, mia: amount - acquired, ustx: spent, 'fills-left': 0n });
});

// Random weeks against exact shares, kept as fractions over a common denominator:
// no seller is ever paid more than their share, and never short by more than
// 1 uSTX per fill (plus what under 1 micro-MIA per fill is worth).
test.each([1, 2, 3])('random deposits, claims and clears pay every seller their share (seed %i)', async (seed) => {
  let state = BigInt(seed) * 7_919n + 1n;
  const rnd = (n: bigint) => { state = (state * 6_364_136_223_846_793_005n + 1_442_695_040_888_963_407n) % (1n << 64n); return (state >> 20n) % n; };
  const ONE = 1n << 200n; // exact enough: shares are rounded at 2^-200
  const w = await world();
  const t = 25, price = w.pool(t)['price-scaled'];
  type Seller = { share: bigint; due: bigint; got: bigint; fills: bigint };
  const sellers = new Map<string, Seller>(w.wallets.map((who) => [who, { share: 0n, due: 0n, got: 0n, fills: 0n }]));
  const claim = (who: string) => { const s = sellers.get(who)!; s.got += w.paid(who, () => w.call('claim', [], who)); };
  let fills = 0;
  for (let week = 0; week < 25; week++) {
    for (let k = rnd(4n); k > 0n; k--) {
      const who = w.wallets[Number(rnd(6n))], s = sellers.get(who)!;
      if (rnd(3n) > 0n || !w.position(who)) {
        const amount = 10_000n * MIA + rnd([1n, 1_000_000n * MIA, 9_000_000n * MIA][Number(rnd(3n))]);
        s.got += w.paid(who, () => w.deposit(who, t, amount));
        s.share = w.position(who)!.mia * ONE; // an exact share restarts at the booked amount
      } else {
        claim(who);
        s.share = (w.position(who)?.mia ?? 0n) * ONE;
      }
    }
    const before = w.pool(t).mia;
    if (before < MIA) continue;
    // a sell-out, all but a little, or any part of the pool
    const want = [before, before - 1n, before - rnd(MIA), before / 10n ** (1n + rnd(5n)), 1n + rnd(before)][Number(rnd(5n))];
    const target = (want * price + PS - 1n) / PS;
    w.fund(target - w.num('budget-ustx'));
    const { acquired, spent } = w.clear();
    if (acquired === 0n) continue;
    fills += 1;
    for (const s of sellers.values()) {
      if (s.share === 0n) continue;
      s.due += (s.share * spent) / before;
      s.share = (s.share * (before - acquired)) / before;
      s.fills += 1n;
    }
    // what the positions show never adds up to more than the pool has
    const shown = w.wallets.map(w.position).filter((p) => p !== null);
    assert.ok(shown.reduce((x, p) => x + p!.mia, 0n) <= w.pool(t).mia);
    assert.ok(shown.reduce((x, p) => x + p!.ustx, 0n) <= w.pool(t).owed);
  }
  assert.ok(fills >= 15, `${fills} fills`);
  for (const [who, s] of sellers) {
    if (w.position(who)) claim(who);
    const short = s.due - s.got * ONE;
    assert.ok(short >= -ONE / 1_000_000n, `${who} was overpaid`);
    assert.ok(short <= 2n * s.fills * ONE, `${who}: short by ${short / ONE} uSTX over ${s.fills} fills`);
  }
});
