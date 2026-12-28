import { test } from 'vitest';
import assert from 'node:assert/strict';
import { Cl } from '@stacks/transactions';
import { M, MIA, STX, err, ok, u, world } from '../lib/book-world.ts';

const T = 49;

// Six pairs of twins with the same amount in one pool. One of each pair claims after
// every fill, the other waits 49, 50, 51, 99, 100 or 101 fills: both get the same.
test('waiting 49 to 101 fills changes nothing', async () => {
  const w = await world();
  const lags = [101, 100, 99, 51]; // wallets 0/1, 2/3, 4/5, 6/7
  for (const batch of [lags, [50, 49, 1, 0]]) {
    const start = batch[0];
    const first = w.pool(T).fills as bigint;
    for (let i = 0; i < start; i++) {
      batch.forEach((lag, j) => { if (lag === start - i) { w.deposit(w.wallets[2 * j], T, 9n * M + 7n * BigInt(j) + 1n); w.deposit(w.wallets[2 * j + 1], T, 9n * M + 7n * BigInt(j) + 1n); } });
      // a sliver, so that 101 fills leave everyone something
      w.clear(STX + BigInt(i * 7919));
      batch.forEach((lag, j) => { if (lag >= start - i) w.claim(w.wallets[2 * j]); });
    }
    assert.equal(w.pool(T).fills - first, BigInt(start));
    w.check();
    batch.forEach((lag, j) => {
      if (!lag) return;
      const [often, once] = [w.wallets[2 * j], w.wallets[2 * j + 1]];
      const r = w.replay(once)!;
      assert.equal(r.behind, lag);
      const seen = w.view(once);
      assert.equal(seen['fills-left'], BigInt(Math.max(0, lag - 50)));
      if (lag > 50) {
        // nothing but a claim gets through, and a refused call changes nothing
        const [stx, mia, before] = [w.stx(once), w.mia(once), w.position(once)];
        err(w.call('deposit', [u(T), u(M)], once), 15037);
        err(w.call('deposit', [u(3), u(M)], once), 15037);
        err(w.call('withdraw', [u(1)], once), 15037);
        err(w.call('withdraw', [u(r.mia)], once), 15037);
        err(w.call('move', [u(3)], once), 15037);
        assert.deepEqual([w.stx(once), w.mia(once), w.position(once)], [stx, mia, before]);
      }
      let claims = 0, paid = 0n;
      do { paid += w.claim(once); claims++; } while (w.replay(once)!.behind);
      assert.equal(claims, Math.max(1, Math.ceil(lag / 50)));
      assert.equal(paid, r.ustx);
      assert.equal(w.claim(once), 0n);
      assert.equal(w.position(once).amount, w.position(often).amount, `lag ${lag}: same MIA`);
      w.check();
      // both leave with all of it
      for (const who of [often, once]) {
        const left = w.position(who).amount as bigint;
        const had = w.mia(who);
        assert.equal(ok(w.call('withdraw', [u(left)], who)).value, 0n);
        assert.equal(w.mia(who) - had, left);
      }
    });
    for (const who of w.wallets) if (w.position(who)) ok(w.call('withdraw', [u(w.replay(who)!.mia)], who));
    w.check();
    assert.deepEqual([w.pool(T).mia, w.pool(T).owed, w.pool(T).sellers], [0n, 0n, 0n]);
  }
});

test('twins are paid the same STX, not only left the same MIA', async () => {
  const w = await world();
  const [often, once] = w.wallets;
  w.deposit(often, T, 9n * M + 1n); w.deposit(once, T, 9n * M + 1n);
  let a = 0n;
  for (let i = 0; i < 101; i++) { w.clear(STX * 50n + BigInt(i * 104_729)); a += w.claim(often); }
  const b = w.claim(once) + w.claim(once) + w.claim(once);
  assert.equal(a, b);
  w.check();
});

test('claim-many with one owner twice, three times, and with strangers', async () => {
  const w = await world();
  const [a, b, c, d] = w.wallets;
  for (const who of [a, b, c]) w.deposit(who, T, 10n * M);
  for (let i = 0; i < 120; i++) w.clear(STX * 20n);
  const due = [a, b, c].map((who) => w.replay(who)!);
  const had = [a, b, c].map(w.stx);
  const many = (list: string[]) => ok(w.call('claim-many', [Cl.list(list.map((x) => Cl.principal(x)))])).value as bigint;
  const paid = many([a, a, d, b, a, a]); // a: 50 + 50 + 20 + nothing, b: 50, d: no position
  assert.equal(w.stx(a) - had[0], due[0].ustx);
  assert.equal(w.replay(a)!.behind, 0);
  assert.equal(w.replay(b)!.behind, 70);
  assert.equal(paid, w.stx(a) - had[0] + w.stx(b) - had[1]);
  w.check();
  assert.equal(many([w.book, d, w.admin]), 0n);
  assert.equal(many(Array(50).fill(b)), due[1].ustx - (paid - due[0].ustx));
  assert.equal(w.stx(b) - had[1], due[1].ustx);
  many([c, c, c]);
  assert.equal(w.stx(c) - had[2], due[2].ustx);
  w.check();
});

test('a pool sold to exactly 0, then refilled by the same and by new sellers', async () => {
  const w = await world();
  const [a, b, c, d] = w.wallets;
  w.deposit(a, T, 3n * M + 1n); w.deposit(b, T, 2n * M + 3n);
  w.clear(w.cost(5n * M + 4n, T));
  assert.deepEqual([w.pool(T).mia, w.pool(T).sellers, w.pool(T).fills], [0n, 2n, 1n]);
  w.check();
  const [ra, rb] = [w.replay(a)!, w.replay(b)!];
  assert.equal(ra.mia, 0n);
  // a sold-out seller deposits again without claiming: paid first, and only from the next fill on
  const had = w.stx(a);
  w.deposit(a, T, M);
  assert.equal(w.stx(a) - had, ra.ustx);
  assert.deepEqual(w.position(a), { pool: 49n, amount: M, 'next-fill': 1n });
  assert.equal(w.pool(T).sellers, 2n);
  w.deposit(c, T, M);
  w.check();
  for (let i = 0; i < 60; i++) w.clear(STX * 3n);
  // b is 60 fills behind but sold out in the first: one claim ends it
  assert.equal(w.view(b)['fills-left'], 0n);
  assert.equal(w.replay(b)!.ustx, rb.ustx);
  assert.equal(w.claim(b), rb.ustx);
  assert.equal(w.position(b), null);
  w.check();
  // b can also go elsewhere straight away
  w.deposit(d, T, M); w.clear(w.cost(w.pool(T).mia, T));
  assert.equal(w.pool(T).mia, 0n);
  const due = w.replay(d)!.ustx, before = w.stx(d);
  w.deposit(d, 7, M);
  assert.equal(w.stx(d) - before, due);
  assert.equal(w.position(d).pool, 7n);
  w.check();
});

test('the last seller out while others are sold out and unclaimed', async () => {
  const w = await world();
  const [a, b, c, d] = w.wallets;
  w.deposit(a, T, M + 1n); w.deposit(b, T, 2n * M + 1n); w.deposit(c, T, 3n * M + 1n);
  w.clear(w.cost(6n * M + 3n, T));
  const due = [a, b, c].map((x) => w.replay(x)!.ustx);
  w.deposit(d, T, M);            // the only one with MIA in the pool
  w.clear(STX * 5n);
  ok(w.call('withdraw', [u(w.replay(d)!.mia)], d)); // leaves; a, b and c still have STX here
  assert.equal(w.pool(T).sellers, 3n);
  assert.ok(w.pool(T).owed >= due[0] + due[1] + due[2]);
  w.check();
  w.recall();       // the DAO takes the budget, not the sellers' STX
  assert.equal(w.stx(w.book), w.v('owed-ustx'));
  w.check();
  [a, b].forEach((x, i) => assert.equal(w.claim(x), due[i]));
  w.check();
  assert.equal(w.claim(c), due[2]);
  assert.deepEqual([w.pool(T).mia, w.pool(T).owed, w.pool(T).sellers, w.pool(T).fills], [0n, 0n, 0n, 2n]);
  w.check();
  // the crumbs are burned by the next clear, and a new seller starts after the old fills
  w.deposit(a, T, M);
  assert.equal(w.position(a)['next-fill'], 2n);
  w.clear(STX * 5n);
  assert.equal(w.v('unowned-mia'), 0n);
  w.check();
});

test('leave, come back, move away and return between fills of one pool', async () => {
  const w = await world();
  const [a, b, c, d] = w.wallets;
  w.deposit(a, T, 5n * M + 3n); w.deposit(b, T, 5n * M + 3n); w.deposit(c, T, 7n * M + 11n);
  let next = 0;
  const step = () => { w.clear(STX * BigInt(10 + next++ % 7)); w.check(); };
  for (let round = 0; round < 12; round++) {
    step();
    ok(w.call('withdraw', [u(w.replay(a)!.mia)], a)); w.check();
    step();
    w.deposit(a, T, 5n * M + BigInt(round)); w.check();
    ok(w.call('move', [u(12 + round)], b)); w.check();
    step();
    ok(w.call('move', [u(T)], b)); w.check();
    assert.equal(w.position(b)['next-fill'], w.pool(T).fills);
    if (round % 3 === 0) { w.deposit(d, T, M + 1n); step(); ok(w.call('withdraw', [u(w.replay(d)!.mia)], d)); w.check(); }
  }
  // c never touched the position
  assert.ok(w.replay(c)!.behind > 36);
  while (w.replay(c)!.behind) w.claim(c);
  w.check();
});

test('a recall between every clear and late claims', async () => {
  const w = await world();
  const [a, b, c] = w.wallets;
  w.deposit(a, T, 10n * M); w.deposit(b, 30, 10n * M); w.deposit(c, 0, 10n * M);
  for (let i = 0; i < 75; i++) {
    w.clear(i % 25 === 24 ? w.cost(w.pool(T).mia + 1000n * MIA, 30) : STX * 9n);
    if (w.budget() > 0n) w.recall();
    assert.equal(w.stx(w.book), w.v('owed-ustx'));
    if (i % 25 === 24) { const r = w.replay(a)!; if (r.mia === 0n && r.behind <= 50) w.deposit(a, T, 10n * M); }
    w.check();
  }
  // nothing but the sellers' STX is left: everyone is paid from it
  for (const who of [a, b, c]) for (let i = 0; i < 3 && w.position(who); i++) w.claim(who);
  w.check();
  assert.ok(w.v('owed-ustx') <= 300n, `${w.v('owed-ustx')} uSTX left`);
});

// One micro-MIA positions round to nothing in the first partial fill and earn 0
test('min-deposit 1: dust sellers cannot take from, or lock, a pool', async () => {
  const w = await world({ minDeposit: 1n });
  const [a, ...small] = w.wallets;
  w.deposit(a, T, M);
  small.forEach((who, i) => w.deposit(who, T, BigInt(i % 3 + 1)));
  for (let i = 0; i < 5; i++) { w.clear(STX * 2n); w.check(); }
  const due = w.replay(a)!;
  small.forEach((who) => { assert.equal(w.claim(who), 0n); assert.equal(w.position(who), null); });
  assert.equal(w.claim(a), due.ustx);
  w.check();
  // alone in the pool, with crumbs of the others in it
  ok(w.call('withdraw', [u(due.mia)], a));
  assert.deepEqual([w.pool(T).mia, w.pool(T).owed], [0n, 0n]);
  w.check();
});

// the old book's weak spot: a pool almost sold out, then a large deposit
test('almost sold out, then large deposits: a clear still pays its price', async () => {
  const w = await world();
  const [a, b] = w.wallets;
  for (let round = 0; round < 6; round++) {
    w.deposit(a, T, 10n * M);
    w.clear(w.cost(w.pool(T).mia - 1_500_000n, T)); // about 1.5 MIA stays
    w.deposit(b, T, 500n * M);
    const before = w.replay(b)!;
    const { spent } = w.clear(STX * 2n);
    const now = w.replay(b)!;
    const [earned, sold] = [now.ustx - before.ustx, before.mia - now.mia];
    assert.ok(spent - earned <= 5n, `spent ${spent}, b earned ${earned}`);
    assert.ok(earned * 100_000_000n >= (sold - 2n) * w.price(T) - 200_000_000n, `sold ${sold} for ${earned}`);
    w.check();
    ok(w.call('withdraw', [u(now.mia)], b));
    const r = w.replay(a)!; if (r.mia) ok(w.call('withdraw', [u(r.mia)], a)); else w.claim(a);
    w.check();
  }
});

test('par, pause and min-deposit changes while a seller is 70 fills behind', async () => {
  const w = await world();
  const [a, b, c] = w.wallets;
  const treasury = 'ST3NBRSFKX28FQ2ZJ1MAKX58HKHSDGNV5N7R21XCP';
  w.deposit(a, T, 10n * M); w.deposit(b, T, 10n * M); w.deposit(c, 20, 10n * M);
  const prices = new Set<bigint>();
  let earned = 0n;
  for (let i = 0; i < 70; i++) {
    if (i % 5 === 4) {
      // up and down by 20M STX: what is recorded stays as it was
      const before = w.replay(a);
      const [from, to] = i % 10 === 4 ? [w.caller, treasury] : [treasury, w.caller];
      ok(w.sim.transferSTX(20n * M, to, from));
      w.gov('update-par');
      assert.deepEqual(w.replay(a), before, 'a new par does not touch earned STX');
      w.check();
    }
    if (i % 7 === 3) { w.gov('set-paused', [Cl.bool(true)]); err(w.call('clear'), 15007); w.gov('set-paused', [Cl.bool(false)]); }
    prices.add(w.price(T));
    const before = w.replay(a)!;
    const { spent, acquired } = w.clear(STX * BigInt(20 + i));
    const now = w.replay(a)!;
    const [got, sold] = [now.ustx - before.ustx, before.mia - now.mia];
    earned += got;
    // half the pool is a's: half of what was bought, at the par of that week
    assert.ok(2n * got <= spent && spent - 2n * got <= 3n && 2n * sold - acquired <= 3n && acquired - 2n * sold <= 3n);
    const worth = sold * w.price(T) / 100_000_000n;
    assert.ok(got <= worth + 1n && worth - got <= 2n, `got ${got} for ${worth}`);
    w.check();
  }
  assert.ok(prices.size >= 2);
  assert.equal(w.replay(a)!.behind, 70);

  // paused: no deposit, move or clear, but claims, and withdrawals once caught up
  w.gov('set-paused', [Cl.bool(true)]);
  err(w.call('withdraw', [u(w.replay(a)!.mia)], a), 15037);
  err(w.call('deposit', [u(T), u(M)], a), 15007);
  err(w.call('move', [u(1)], a), 15007);
  w.gov('set-min-deposit', [u(1_000_000n * M)]); // far above any position
  const had = w.stx(a);
  w.claim(a); w.check();
  assert.equal(w.replay(a)!.behind, 20);
  const left = w.replay(a)!.mia;
  err(w.call('withdraw', [u(1)], a), 15005);     // would leave a position under the minimum
  err(w.call('withdraw', [u(left - 1n)], a), 15005);
  assert.equal(ok(w.call('withdraw', [u(left)], a)).value, 0n); // all of it always goes, with the last 20 fills
  assert.equal(w.stx(a) - had, earned);
  w.check();
  w.gov('set-paused', [Cl.bool(false)]);
  err(w.call('deposit', [u(T), u(M)], a), 15005);
  w.claim(b);
  assert.equal(ok(w.call('move', [u(48)], b)).value, w.position(b).amount); // a move has no minimum
  w.claim(c);
  w.check();
});

test('contracts as sellers, claimed for by others', async () => {
  const w = await world();
  const [a] = w.wallets;
  const [x, y, z] = w.contracts;
  const amount = 10n * M;
  for (let i = 0; i < 3; i++) ok(w.asContract(i, 'deposit', [u(T), u(amount + BigInt(-i))]));
  w.deposit(a, T, amount);
  for (let i = 0; i < 101; i++) w.clear(STX * 30n);
  w.check();
  const due = [x, y, z].map((p) => w.replay(p)!);
  for (const fn of ['withdraw', 'move', 'deposit']) for (let i = 0; i < 3; i++) {
    const args = { withdraw: [u(due[i].mia)], move: [u(3), u(due[i].mia)], deposit: [u(T), u(M)] }[fn]!;
    err(w.asContract(i, fn, args), 15037);
  }
  const had = [x, y, z].map(w.stx);
  // x claims as itself, a stranger claims for y, a batch pays z and the others again
  for (let i = 0; i < 3; i++) ok(w.asContract(0, 'claim'));
  for (let i = 0; i < 3; i++) w.claim(y, a);
  for (let i = 0; i < 3; i++) ok(w.call('claim-many', [Cl.list([z, y, x, w.book, z].map((p) => Cl.principal(p)))]));
  [x, y, z].forEach((p, i) => { assert.equal(w.stx(p) - had[i], due[i].ustx); assert.equal(w.replay(p)!.mia, due[i].mia); });
  w.check();
  // a move needs an allowance for the MIA, and a refused one leaves everything as it was
  const before = w.position(x);
  err(w.asContract(0, 'move', [u(3), u(due[0].mia - 1n)]), 0);
  assert.deepEqual(w.position(x), before);
  ok(w.asContract(0, 'move', [u(3), u(due[0].mia)]));
  ok(w.asContract(1, 'withdraw', [u(due[1].mia)]));
  assert.equal(w.replay(y), null);
  w.check();
});

test('8 billion MIA in one pool and clears of hundreds of millions of STX', async () => {
  const w = await world({ supply: 99n * M }); // par is about 2 STX per MIA
  const each = [100, 99, 101, 100, 98, 102, 100, 100];
  w.wallets.forEach((who, i) => w.deposit(who, 0, BigInt(each[i]) * 10n * M + BigInt(i)));
  assert.equal(w.pool(0).mia, 8_000n * M + 28n);
  w.check();
  const rich = [...w.wallets, w.caller, w.admin].filter((p) => w.stx(p) > 90n * M);
  let total = 0n;
  // 270M, then what is left in pieces, one of them the smallest budget there is
  rich.slice(0, 3).forEach((from, i) => w.fundTo(90n * M * BigInt(i + 1), from));
  let r = w.clear(); total += r.spent;
  assert.ok(r.spent > 269n * M, `spent ${r.spent}`);
  w.check();
  r = w.clear(STX); total += r.spent; w.check();
  for (const from of rich.slice(3, 6)) { w.fundTo(90n * M, from); r = w.clear(); total += r.spent; w.check(); }
  assert.ok(total > 530n * M, `${total}`);
  const had = w.wallets.map(w.stx);
  w.wallets.forEach((who) => w.claim(who));
  const paid = w.wallets.reduce((sum, who, i) => sum + w.stx(who) - had[i], 0n);
  assert.ok(total - paid <= 8n * 5n, `${total - paid} uSTX not paid out`);
  // equal shares are paid equally
  assert.ok(w.stx(w.wallets[0]) - had[0] - (w.stx(w.wallets[3]) - had[3]) <= 5n);
  w.check();
});

test('pools at 1 MIA, one micro-MIA under it, and sold down to it', async () => {
  const w = await world({ minDeposit: 1n });
  const [a, b, c, d, e] = w.wallets;
  w.deposit(a, 49, MIA - 1n); w.deposit(b, 48, MIA); w.deposit(c, 47, 100_000n * MIA);
  let r = w.clear(w.cost(100_001n * MIA, 47));
  // pool 49 is skipped and keeps its MIA, pool 48 sells out
  assert.deepEqual([w.pool(49).mia, w.pool(49).fills, w.pool(48).mia, w.pool(47).mia], [MIA - 1n, 0n, 0n, 0n]);
  assert.equal(r.acquired, 100_001n * MIA);
  w.check();
  assert.equal(w.claim(b), MIA * w.price(47) / 100_000_000n);
  // one more micro-MIA and pool 49 can be sold
  w.deposit(e, 49, 1n); w.deposit(d, 40, 100_000n * MIA);
  w.clear(w.cost(1_000_000n + 50_000n * MIA, 40));
  assert.deepEqual([w.pool(49).mia, w.pool(49).fills], [0n, 1n]);
  w.check();
  assert.equal(w.claim(e), 0n); // 1 micro-MIA is worth less than 1 uSTX
  assert.equal(w.claim(a), (MIA - 1n) * w.fill(49n, 0n).ustx / MIA);
  w.claim(c); w.check();
  // sold down to under 1 MIA: it stays, is skipped, and the seller can take it out
  w.clear(w.cost(w.pool(40).mia - 999_000n, 40));
  const stub = w.pool(40).mia as bigint;
  assert.ok(stub > 0n && stub < MIA, `${stub}`);
  const fills = w.pool(40).fills;
  w.deposit(a, 39, 1_000_000n * MIA);
  for (let i = 0; i < 3; i++) { w.clear(STX * 2n); w.check(); }
  assert.equal(w.pool(40).fills, fills);
  const left = w.replay(d)!.mia;
  assert.ok(left <= stub);
  ok(w.call('withdraw', [u(left)], d));
  assert.deepEqual([w.pool(40).mia, w.pool(40).owed, w.pool(40).sellers], [0n, 0n, 0n]);
  w.check();
});

// Random calls by 8 sellers over 6 pools; three of them stay away for long.
const SEEDS = (process.env.SEEDS ?? '1,2,3').split(',').map(BigInt);
const STEPS = Number(process.env.STEPS ?? 260);
for (const seed of SEEDS) test(`random calls, seed ${seed}`, async () => {
  const w = await world({ minDeposit: seed % 2n ? 10_000n * MIA : 1n });
  let x = seed * 0x9e3779b97f4a7c15n;
  const rnd = (n: bigint) => { x = (x * 6364136223846793005n + 1442695040888963407n) & ((1n << 64n) - 1n); return (x >> 20n) % n; };
  const pools = [49, 48, 40, 25, 1, 0];
  const pick = () => pools[Number(rnd(6n))];
  const done: Record<string, number> = {}, note = (k: string) => { done[k] = (done[k] ?? 0) + 1; };
  let maxBehind = 0;
  for (let i = 0; i < STEPS; i++) {
    const seat = Number(rnd(8n)), who = w.wallets[seat], r = w.replay(who);
    maxBehind = Math.max(maxBehind, r?.behind ?? 0);
    const kind = rnd(20n);
    if (kind < 9n) {
      const t = pick(), all = w.pool(t).mia as bigint;
      // small, about a pool, or a little beside a whole pool
      // (mostly small, in a row, so that the sellers who are away fall far behind)
      const big = rnd(25n) === 0n;
      const target = big ? (all && rnd(2n) ? w.cost(all, t) + rnd(5n) - 2n : w.cost(rnd(20n * M) + 1n, pick())) : 0n;
      for (let n = big ? 1n : 1n + rnd(9n); n > 0n; n--) { w.clear(big ? target : STX * (1n + rnd(40n)) + rnd(STX)); note(big ? 'big clear' : 'clear'); }
    } else if (kind === 9n) { if (w.budget()) { w.recall(); note('recall'); } }
    else if (kind === 10n) {
      const list = Array.from({ length: Number(rnd(50n)) + 1 }, () => w.wallets[Number(rnd(rnd(9n) ? 5n : 8n))]);
      const before = new Map(w.wallets.map((p) => [p, w.replay(p)]));
      ok(w.call('claim-many', [Cl.list(list.map((p) => Cl.principal(p)))])); note('claim-many');
      for (const p of w.wallets) if (before.get(p)) assert.equal(w.replay(p)?.mia ?? 0n, before.get(p)!.mia);
    } else if (seat >= 5 && rnd(10n)) continue; // away
    else if (kind < 14n) {
      const t = r && r.mia ? r.pool : seat >= 5 ? 49 : pick(), amount = 10_000n * MIA + rnd(10n * M - 10_000n * MIA);
      const res = w.call('deposit', [u(t), u(amount)], who);
      if (r?.open) { err(res, 15037); note('refused'); } else {
        assert.equal(ok(res).value, (r?.mia ?? 0n) + amount); note('deposit');
        assert.equal(w.position(who).amount, (r?.mia ?? 0n) + amount);
      }
    } else if (kind < 16n && r?.mia) {
      const res = w.call('withdraw', [u(rnd(3n) ? r.mia : r.mia / 2n + 1n)], who);
      if (r.open) { err(res, 15037); note('refused'); } else { note(`withdraw ${res.result.type}`); }
    } else if (kind < 18n && r?.mia) {
      const t = pick(), res = w.call('move', [u(t)], who);
      if (t === r.pool) err(res, r.open ? 15037 : 15034); else if (r.open) { err(res, 15037); note('refused'); } else {
        assert.equal(ok(res).value, r.mia); note('move');
      }
    } else if (r) { w.claim(who); note('claim'); }
    w.check();
  }
  // everyone out: the book keeps the budget and nothing else
  for (const who of w.wallets) {
    while (w.replay(who)?.behind) w.claim(who);
    const r = w.replay(who);
    if (r) ok(w.call('withdraw', [u(r.mia)], who));
    w.check();
  }
  assert.equal(w.v('owed-ustx'), 0n);
  assert.equal(w.mia(w.book), w.v('unowned-mia'));
  console.error('SEED', String(seed), JSON.stringify(done), 'max behind', maxBehind, 'crumbs', String(w.v('unowned-mia')));
});
