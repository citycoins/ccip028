import { test } from 'vitest';
import { fileURLToPath } from 'node:url';
import { dirname, resolve } from 'node:path';
import assert from 'node:assert/strict';
import { initSimnet } from '@stacks/clarinet-sdk';
import { Cl, cvToString } from '@stacks/transactions';

// Random calls against a second implementation of the pool accounting that works
// the other way round: it keeps no records, it applies every fill to every seller
// right away. The contract does it when a seller acts, 50 fills at a time. Results,
// refusals, payments and all totals must be the same, to the micro-unit.
const manifest = resolve(dirname(fileURLToPath(import.meta.url)), '../.build/book-real/Clarinet.toml');
const B = 'ccd015-redemption-book-mia-stx';
const PS = 100_000_000n, MIA = 1_000_000n, STX = 1_000_000n, LIMIT = 50;
const MIN = 10_000n * MIA, WEEKS = 160;
const u = Cl.uint, p = Cl.principal;

type Share = { ustx: bigint; mia: bigint };
// `mia` as last paid out, the shares since then, and how many fills the pool had since then
type Seller = { pool: number; mia: bigint; shares: Share[]; missed: number };
type Pool = { mia: bigint; fills: bigint; sellers: bigint; owed: bigint };

class Model {
  pools = new Map<number, Pool>();
  sellers = new Map<string, Seller>();
  par = 0n; budget = 0n; bought = 0n; spent = 0n; unowned = 0n; burnedCrumbs = 0n;
  pool(t: number) { if (!this.pools.has(t)) this.pools.set(t, { mia: 0n, fills: 0n, sellers: 0n, owed: 0n }); return this.pools.get(t)!; }
  price(t: number) { return (this.par * BigInt(100 - t)) / 100n; }
  owed() { return [...this.pools.values()].reduce((x, q) => x + q.owed, 0n); }

  // what one call can pay a seller, and what is left after it
  due(who: string) {
    const s = this.sellers.get(who);
    if (!s) return null;
    const now = s.shares.slice(0, LIMIT);
    const mia = now.length ? now.at(-1)!.mia : s.mia;
    return { pool: s.pool, ustx: now.reduce((x, f) => x + f.ustx, 0n), mia, left: mia === 0n ? 0 : Math.max(0, s.missed - LIMIT) };
  }
  pay(who: string) {
    const d = this.due(who)!, s = this.sellers.get(who)!;
    this.pool(s.pool).owed -= d.ustx;
    this.sellers.set(who, { pool: s.pool, mia: d.mia, shares: s.shares.slice(LIMIT), missed: d.left });
    return d;
  }
  // a seller without MIA is gone; the last one leaves the crumbs
  drop(who: string) {
    const q = this.pool(this.sellers.get(who)!.pool);
    this.sellers.delete(who);
    q.sellers -= 1n;
    if (q.sellers > 0n) return;
    this.budget += q.owed; this.spent -= q.owed; this.unowned += q.mia;
    q.owed = 0n; q.mia = 0n;
  }
  claim(who: string): bigint | null {
    if (!this.sellers.has(who)) return null;
    const d = this.pay(who);
    if (d.mia === 0n) this.drop(who);
    return d.ustx;
  }
  // [result or error code, STX paid to the seller]
  deposit(who: string, t: number, amount: bigint): [string, bigint] {
    const d = this.due(who);
    if (d && d.left > 0) return ['(err u15037)', 0n];
    if (d && d.mia > 0n && d.pool !== t) return ['(err u15033)', 0n];
    const total = (d?.mia ?? 0n) + amount;
    if (total < MIN) return ['(err u15005)', 0n];
    if (d) { this.pay(who); if (d.pool !== t) this.drop(who); }
    const q = this.pool(t);
    if (!this.sellers.has(who)) q.sellers += 1n;
    q.mia += amount;
    this.sellers.set(who, { pool: t, mia: total, shares: [], missed: 0 });
    return [`(ok u${total})`, d?.ustx ?? 0n];
  }
  withdraw(who: string, amount: bigint, frozen: boolean): [string, bigint] {
    const d = this.due(who);
    if (d && d.left > 0) return ['(err u15037)', 0n];
    if (!d) return ['(err u15002)', 0n];
    if (frozen) return ['(err u15031)', 0n];
    if (amount > d.mia) return ['(err u15001)', 0n];
    const total = d.mia - amount;
    if (total > 0n && total < MIN) return ['(err u15005)', 0n];
    this.pay(who);
    this.pool(d.pool).mia -= amount;
    this.sellers.get(who)!.mia = total;
    if (total === 0n) this.drop(who);
    return [`(ok u${total})`, d.ustx];
  }
  move(who: string, t: number, frozen: boolean): [string, bigint] {
    const d = this.due(who);
    if (d && d.left > 0) return ['(err u15037)', 0n];
    if (!d || d.mia === 0n) return ['(err u15002)', 0n];
    if (d.pool === t) return ['(err u15034)', 0n];
    if (frozen && t < d.pool) return ['(err u15031)', 0n];
    this.pay(who);
    this.pool(d.pool).mia -= d.mia;
    this.drop(who);
    const q = this.pool(t);
    q.sellers += 1n; q.mia += d.mia;
    this.sellers.set(who, { pool: t, mia: d.mia, shares: [], missed: 0 });
    return [`(ok u${d.mia})`, d.ustx];
  }
  // one price for all: that of the dearest pool the budget reaches, cheapest first
  clear() {
    const offers = [...this.pools].filter(([, q]) => q.mia >= MIA).sort((a, b) => b[0] - a[0]);
    const funds = this.budget < STX ? 0n : this.budget * PS;
    const buys: [number, bigint][] = [];
    let price = 0n, sum = 0n;
    for (const [t, q] of offers) {
      const whole = (sum + q.mia) * this.price(t) <= funds;
      const take = whole ? q.mia : funds / this.price(t) - sum;
      if (take > 0n) { buys.push([t, take]); price = this.price(t); sum += take; }
      if (!whole) break;
    }
    let spent = 0n;
    for (const [t, take] of buys) {
      const q = this.pool(t), before = q.mia, after = before - take, ustx = (take * price) / PS;
      for (const s of this.sellers.values()) {
        if (s.pool !== t) continue;
        const mia = s.shares.length ? s.shares.at(-1)!.mia : s.mia;
        s.missed += 1;
        if (mia > 0n) s.shares.push({ ustx: (mia * ustx) / before, mia: (mia * after) / before });
      }
      q.mia = after; q.owed += ustx; q.fills += 1n; spent += ustx;
    }
    this.budget -= spent; this.spent += spent; this.bought += sum;
    this.burnedCrumbs += this.unowned; this.unowned = 0n;
    return { acquired: sum, spent, price };
  }
}

async function world() {
  const sim = await initSimnet(manifest, true, { trackCoverage: false, trackCosts: false });
  const accounts = sim.getAccounts(), admin = accounts.get('deployer')!, caller = accounts.get('wallet_7')!;
  const sellers = [1, 2, 3, 4, 5, 6].map((i) => accounts.get(`wallet_${i}`)!);
  const call = (fn: string, args: any[], who: string) => sim.callPublicFn(B, fn, args, who).result as any;
  const read = (fn: string, args: any[] = []) => sim.callReadOnlyFn(B, fn, args, admin).result as any;
  const good = (r: any) => { assert.equal(r.type, 'ok', cvToString(r)); return r.value; };
  good(sim.callPublicFn('mock-mia', 'transfer', [u(97_917_696_000n * MIA), p(admin), p(caller), Cl.none()], admin).result);
  good(sim.callPublicFn('mock-base-dao', 'set-extension', [p(admin), Cl.bool(true)], admin).result);
  good(call('set-min-deposit', [u(MIN)], admin));
  good(call('update-par', [], admin));
  // the mock token mints for a sender who is short: give the sellers plenty instead
  for (const who of sellers) good(sim.callPublicFn('mock-mia', 'transfer', [u(10_000_000_000n * MIA), p(admin), p(who), Cl.none()], admin).result);
  return { sim, admin, caller, sellers, call, read, good };
}

const SEEDS = process.env.SEEDS?.split(',').map(Number) ?? [11, 12, 13];
test.each(SEEDS)('random calls give the same result as applying every fill at once (seed %i)', async (seed) => {
  let state = BigInt(seed) * 7_919n + 1n;
  const rnd = (n: bigint) => { state = (state * 6_364_136_223_846_793_005n + 1_442_695_040_888_963_407n) % (1n << 64n); return (state >> 20n) % n; };
  const pick = <T>(xs: T[]) => xs[Number(rnd(BigInt(xs.length)))];
  const w = await world(), m = new Model();
  const POOLS = [10, 11, 40], [awayA, awayB] = w.sellers;
  const seen: Record<string, number> = {};
  let behind = false;
  const note = (k: string) => { seen[k] = (seen[k] ?? 0) + 1; };
  const stxOf = (who: string) => w.sim.getAssetsMap().get('STX')?.get(who) ?? 0n;
  const miaOf = (who: string) => [...w.sim.getAssetsMap()].find(([k]) => k.includes('miamicoin') && !k.includes('v1'))![1].get(who) ?? 0n;
  m.par = w.read('get-par-scaled').value;

  const compare = (at: string) => {
    const info = w.read('get-info').value;
    const real = [info['budget-ustx'], info['owed-ustx'], info['total-bought-mia'], info['total-spent-ustx'], info['unowned-mia'], info['total-unowned-burned']].map((v: any) => v.value);
    assert.deepEqual(real, [m.budget, m.owed(), m.bought, m.spent, m.unowned, m.burnedCrumbs], at);
    let held = m.unowned;
    for (const t of POOLS) {
      const q = w.read('get-pool', [u(t)]).value, e = m.pool(t);
      assert.deepEqual([q.mia.value, q.fills.value, q.sellers.value, q.owed.value], [e.mia, e.fills, e.sellers, e.owed], `${at}: pool ${t}`);
      held += e.mia;
    }
    assert.equal(miaOf(`${w.admin}.${B}`), held, `${at}: the book's MIA`);
    for (const who of w.sellers) {
      const r = w.read('get-position', [p(who)]), d = m.due(who);
      const shown = r.type === 'none' ? null : r.value.value;
      assert.deepEqual(shown && [shown.pool.value, shown.mia.value, shown.ustx.value, shown['fills-left'].value],
        d && [BigInt(d.pool), d.mia, d.ustx, BigInt(d.left)], `${at}: ${who}`);
    }
  };
  // one seller's call: same answer, same STX paid, same MIA moved
  const act = (who: string, fn: string, args: any[], [expected, pays]: [string, bigint], miaOut: bigint, at: string) => {
    const stx = stxOf(who), mia = miaOf(who);
    assert.equal(cvToString(w.call(fn, args, who)), expected, `${at}: ${fn}`);
    assert.equal(stxOf(who) - stx, pays, `${at}: ${fn} pays`);
    if (expected.startsWith('(ok')) assert.equal(mia - miaOf(who), miaOut, `${at}: ${fn} moves MIA`);
    note(expected.startsWith('(ok') ? fn : `${fn} ${expected}`);
  };
  const oneCall = (frozen: boolean, at: string) => {
    // two sellers stay away for months, the others act often
    const who = behind && rnd(25n) === 0n ? pick([awayA, awayB]) : pick(w.sellers.slice(2));
    const has = m.due(who);
    switch (Number(rnd(8n))) {
      case 0: case 1: case 2: {
        const t = has && rnd(6n) > 0n ? has.pool : pick(POOLS);
        const amount = pick([1n, MIN, MIN + rnd(MIN), rnd(1_000_000n * MIA) + 1n, 9_000_000n * MIA]);
        return act(who, 'deposit', [u(t), u(amount)], m.deposit(who, t, amount), amount, at);
      }
      case 3: {
        const amount = has && has.mia > 0n ? pick([has.mia, has.mia, has.mia + 1n, 1n, rnd(has.mia) + 1n]) : 1n;
        return act(who, 'withdraw', [u(amount)], m.withdraw(who, amount, frozen), -amount, at);
      }
      case 4: { const t = pick(POOLS); return act(who, 'move', [u(t)], m.move(who, t, frozen), 0n, at); }
      case 5: { const got = m.claim(who); return act(who, 'claim', [], [got === null ? '(err u15002)' : `(ok u${got})`, got ?? 0n], 0n, at); }
      case 6: {
        // the same owner twice, and one without a position
        const list = [who, pick(w.sellers.slice(2)), who, w.caller];
        const total = list.reduce((x, o) => x + (m.claim(o) ?? 0n), 0n);
        assert.equal(cvToString(w.call('claim-many', [Cl.list(list.map((o) => p(o)))], w.caller)), `(ok u${total})`, `${at}: claim-many`);
        return note('claim-many');
      }
      default: {
        if (rnd(4n) > 0n) return;
        const expected = m.budget > 0n ? 'ok' : '(err u15010)';
        const r = w.call('dao-recall-stx', [], w.admin);
        if (expected === 'ok') { assert.equal(r.value.value.payload.value.amount.value, m.budget, `${at}: recall`); m.budget = 0n; note('recall'); }
        else assert.equal(cvToString(r), expected);
      }
    }
  };

  for (const [i, who] of [awayA, awayB].entries()) act(who, 'deposit', [u(40), u(9_000_000n * MIA)], m.deposit(who, 40, 9_000_000n * MIA), 9_000_000n * MIA, `start ${i}`);
  for (let week = 0; week < WEEKS; week++) {
    // the first time the two are over 50 fills behind: every change of their MIA is refused
    if (!behind && [awayA, awayB].every((who) => m.due(who)!.left > 0)) {
      behind = true;
      for (const who of [awayA, awayB]) {
        act(who, 'deposit', [u(40), u(MIN)], m.deposit(who, 40, MIN), 0n, `week ${week}, behind`);
        act(who, 'withdraw', [u(1n)], m.withdraw(who, 1n, false), 0n, `week ${week}, behind`);
        act(who, 'move', [u(41)], m.move(who, 41, false), 0n, `week ${week}, behind`);
      }
    }
    for (let k = rnd(4n); k > 0n; k--) oneCall(false, `week ${week}`);
    const closes = Number(w.read('get-info').value['closes-at'].value);
    w.sim.mineEmptyBurnBlocks(closes - 100 - w.sim.burnBlockHeight);
    for (let k = rnd(3n); k > 0n; k--) oneCall(true, `week ${week}, frozen`);
    w.sim.mineEmptyBurnBlocks(Math.max(0, closes - w.sim.burnBlockHeight));
    // mostly a small part of what is offered, now and then more than all. Until the two
    // are far behind, only parts of their pool, the cheapest
    const value = (behind ? POOLS : [40]).reduce((x, t) => x + (m.pool(t).mia * m.price(t)) / PS, 0n);
    const goal = pick([0n, 2n * STX, 2n * STX, value / 200n, value / 100n, value / 50n, value / 50n, value / 30n, value / 20n, behind && rnd(4n) === 0n ? value + STX : 3n * STX]);
    if (goal > m.budget) { w.good(w.sim.transferSTX(goal - m.budget, `${w.admin}.${B}`, w.admin).result); m.budget = goal; }
    const r = w.good(w.call('clear', [], w.caller)).value, e = m.clear();
    assert.deepEqual([r.acquired.value, r.spent.value, r['price-scaled'].value], [e.acquired, e.spent, e.price], `week ${week}: clear`);
    compare(`week ${week}`);
  }
  // everyone catches up and leaves; the book owes nothing and holds only the budget
  for (const who of w.sellers) {
    while ((m.due(who)?.left ?? 0) > 0) { const got = m.claim(who)!; act(who, 'claim', [], [`(ok u${got})`, got], 0n, 'end'); }
    const d = m.due(who);
    if (d && d.mia > 0n) act(who, 'withdraw', [u(d.mia)], m.withdraw(who, d.mia, false), -d.mia, 'end');
    else if (d) { const got = m.claim(who)!; act(who, 'claim', [], [`(ok u${got})`, got], 0n, 'end'); }
  }
  compare('end');
  assert.equal(m.owed(), 0n);
  assert.equal(stxOf(`${w.admin}.${B}`), m.budget);
  // the run reached what it is for
  for (const fn of ['deposit', 'withdraw', 'move']) assert.ok(seen[fn] > 5 && seen[`${fn} (err u15037)`] >= 2, JSON.stringify(seen));
  assert.ok(seen.claim > 5 && seen['claim-many'] > 5 && seen.recall > 0, JSON.stringify(seen));
});
