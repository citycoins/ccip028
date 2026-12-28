import { fileURLToPath } from 'node:url';
import { dirname, resolve } from 'node:path';
import assert from 'node:assert/strict';
import { initSimnet } from '@stacks/clarinet-sdk';
import { Cl, cvToString } from '@stacks/transactions';

// The book with production limits, checked from its raw storage: `replay` applies
// the recorded fills with this file's own arithmetic (all of them, no 50-fill cut),
// never with the contract's `walk` or `get-position`.
//
// `check` also compares the book's MIA with its pools. The mock token mints when a
// sender is short, the book included, so a MIA shortfall shows only there.
const manifest = process.env.BOOK_MANIFEST
  ?? resolve(dirname(fileURLToPath(import.meta.url)), '../.build/book-real/Clarinet.toml');
export const B = 'ccd015-redemption-book-mia-stx';
export const MIA = 1_000_000n, STX = 1_000_000n, M = 1_000_000n * MIA;
export const u = Cl.uint;

export const ok = (r: any) => { assert.equal(r.result.type, 'ok', cvToString(r.result)); return r.result.value; };
export const err = (r: any, code: number) => assert.equal(cvToString(r.result), `(err u${code})`);
const plain = (cv: any): any => cv.type === 'none' ? null : cv.type === 'some' ? plain(cv.value)
  : cv.type === 'tuple' ? Object.fromEntries(Object.entries(cv.value).map(([k, v]) => [k, plain(v)])) : cv.value;

export async function world({ supply = 97_917_696_000n * MIA, minDeposit = 10_000n * MIA } = {}) {
  const sim = await initSimnet(manifest, true, { trackCoverage: false, trackCosts: false });
  const accounts = sim.getAccounts();
  const admin = accounts.get('deployer')!;
  const wallets = [1, 2, 3, 4, 5, 6, 7, 8].map((i) => accounts.get(`wallet_${i}`)!);
  const caller = accounts.get('faucet')!;
  const book = `${admin}.${B}`;
  const call = (fn: string, args: any[] = [], sender = caller) => sim.callPublicFn(B, fn, args, sender);
  const gov = (fn: string, args: any[] = []) => ok(sim.callPublicFn('mock-book-extension', fn, args, admin));
  const v = (name: string) => plain(sim.getDataVar(B, name)) as bigint;
  const stx = (who: string) => sim.getAssetsMap().get('STX')?.get(who) ?? 0n;
  const mia = (who: string) => plain((sim.callReadOnlyFn('mock-mia', 'get-balance', [Cl.principal(who)], admin).result as any).value) as bigint;
  const pool = (t: number) => plain(sim.getMapEntry(B, 'pools', u(t))) ?? { mia: 0n, fills: 0n, sellers: 0n, owed: 0n };
  const fill = (t: bigint, i: bigint) => plain(sim.getMapEntry(B, 'fills', Cl.tuple({ pool: u(t), index: u(i) })));
  const position = (who: string) => plain(sim.getMapEntry(B, 'positions', Cl.principal(who)));
  const view = (who: string) => plain(sim.callReadOnlyFn(B, 'get-position', [Cl.principal(who)], admin).result);

  // everything `who` has earned and still owns, how many fills are not applied, and
  // whether MIA is left after the next 50 (`open`: then only a claim goes through)
  const replay = (who: string) => {
    const p = position(who);
    if (!p) return null;
    const end = pool(Number(p.pool)).fills as bigint;
    assert.ok(p['next-fill'] <= end, 'next-fill within the pool\'s fills');
    assert.ok(p.amount > 0n, 'a stored position is never empty');
    let [m, s, open] = [p.amount as bigint, 0n, false];
    for (let i = p['next-fill'] as bigint; i < end; i++) {
      const f = fill(p.pool, i);
      assert.ok(f, `fill ${i} of pool ${p.pool} is recorded`);
      if (i === p['next-fill'] + 50n) open = m > 0n;
      s += m * f.ustx / f['mia-before'];
      m = m * f['mia-after'] / f['mia-before'];
    }
    return { pool: Number(p.pool), mia: m, ustx: s, open, behind: Number(end - p['next-fill']) };
  };

  // mock-book-seller-0 to -3: contracts that sell as themselves
  const contracts = [0, 1, 2, 3].map((i) => `${admin}.mock-book-seller-${i}`);
  const asContract = (i: number, fn: string, args: any[] = []) => sim.callPublicFn(contracts[i], fn, args, caller);
  const sellers = [...wallets, ...contracts];
  // each fill loses under 1 uSTX and 1 micro-MIA per seller; owners of those crumbs: nobody
  const crumbs = new Map<number, bigint>();
  const check = () => {
    const live = sellers.map(replay).filter(Boolean) as NonNullable<ReturnType<typeof replay>>[];
    let [owed, held] = [0n, 0n];
    for (let t = 0; t < 50; t++) {
      const p = pool(t);
      const here = live.filter((x) => x.pool === t);
      const [m, s] = [here.reduce((a, x) => a + x.mia, 0n), here.reduce((a, x) => a + x.ustx, 0n)];
      owed += p.owed; held += p.mia;
      assert.equal(p.sellers, BigInt(here.length), `pool ${t}: sellers`);
      assert.ok(m <= p.mia, `pool ${t}: sellers own ${m} of ${p.mia} micro-MIA`);
      assert.ok(s <= p.owed, `pool ${t}: sellers earned ${s} of ${p.owed} uSTX owed`);
      const dust = crumbs.get(t) ?? 0n;
      assert.ok(p.mia - m <= dust && p.owed - s <= 4n * dust, `pool ${t}: ${p.mia - m} micro-MIA, ${p.owed - s} uSTX of nobody (at most ${dust})`);
      if (!here.length) assert.ok(p.mia === 0n && p.owed === 0n, `pool ${t} without sellers is empty`);
    }
    assert.equal(owed, v('owed-ustx'), 'owed-ustx is the sum of the pools');
    assert.ok(stx(book) >= owed, `the book holds ${stx(book)} uSTX and owes ${owed}`);
    assert.equal(mia(book), held + v('unowned-mia'), 'the book holds the pools\' MIA');
    assert.ok(v('total-spent-ustx') >= owed);
  };
  const budget = () => { const b = stx(book) - v('owed-ustx'); return b > 0n ? b : 0n; };
  const fundTo = (target: bigint, from = admin) => { if (target > budget()) ok(sim.transferSTX(target - budget(), book, from)); };
  const clear = (target?: bigint) => {
    if (target !== undefined) fundTo(target);
    const n = Number(v('closes-at') - BigInt(sim.burnBlockHeight));
    if (n > 0) sim.mineEmptyBurnBlocks(n);
    const before = Array.from({ length: 50 }, (_, t) => pool(t));
    const preview = plain(sim.callReadOnlyFn(B, 'preview-clear', [], admin).result);
    const had = budget();
    const r = plain(ok(call('clear')));
    assert.equal(r.acquired, preview.acquired);
    assert.ok(r.spent <= had, `spent ${r.spent} of ${had}`);
    before.forEach((p, t) => {
      const now = pool(t);
      assert.ok(now.fills === p.fills || now.fills === p.fills + 1n, 'at most one fill per clear');
      if (now.fills > p.fills) crumbs.set(t, (crumbs.get(t) ?? 0n) + p.sellers + 1n);
    });
    return r as { acquired: bigint; spent: bigint };
  };
  // one claim, checked against the replay of at most 50 fills
  const claim = (who: string, by = caller) => {
    const [had, before] = [stx(who), replay(who)!];
    const paid = plain(ok(call('claim-for', [Cl.principal(who)], by))) as bigint;
    assert.equal(stx(who) - had, paid);
    const after = replay(who);
    assert.equal(paid + (after?.ustx ?? 0n), before.ustx, 'paid now and still owed add up');
    assert.equal(after?.mia ?? 0n, before.mia, 'a claim leaves the unsold MIA');
    if (before.mia > 0n) assert.equal(after!.behind, Math.max(0, before.behind - 50));
    return paid;
  };
  const deposit = (who: string, t: number, amount: bigint) => {
    for (; amount > 0n; amount -= 10n * M) ok(call('deposit', [u(t), u(amount > 10n * M ? 10n * M : amount)], who));
  };
  const price = (t: number) => v('par-scaled') * (10_000n - BigInt(t) * 100n) / 10_000n;
  // the smallest budget that buys `amount` micro-MIA at pool t's price
  const cost = (amount: bigint, t: number) => (amount * price(t) + 99_999_999n) / 100_000_000n;

  ok(sim.callPublicFn('mock-mia', 'transfer', [u(supply), Cl.principal(admin), Cl.principal(caller), Cl.none()], admin));
  ok(sim.callPublicFn('mock-base-dao', 'set-extension', [Cl.contractPrincipal(admin, 'mock-book-extension'), Cl.bool(true)], admin));
  // the deployer acts as an extension too: mock-book-extension has no recall
  ok(sim.callPublicFn('mock-base-dao', 'set-extension', [Cl.principal(admin), Cl.bool(true)], admin));
  const recall = () => ok(call('dao-recall-stx', [], admin));
  gov('set-min-deposit', [u(minDeposit)]);
  gov('update-par');
  gov('set-paused', [Cl.bool(false)]);
  return { sim, recall, contracts, asContract, admin, wallets, caller, book, call, gov, v, stx, mia, pool, fill, position, view, replay, check, budget, fundTo, clear, claim, deposit, price, cost, crumbs };
}
export type World = Awaited<ReturnType<typeof world>>;
