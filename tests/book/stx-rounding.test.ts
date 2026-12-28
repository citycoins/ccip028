import { test } from 'vitest';
import { fileURLToPath } from 'node:url';
import { dirname, resolve } from 'node:path';
import assert from 'node:assert/strict';
import { initSimnet } from '@stacks/clarinet-sdk';
import { Cl, cvToString } from '@stacks/transactions';

// The book with its production dust limits (tests/book/build.py). Swarm
// sw_afpxtya5: a running sum S held the STX earned per unit, scaled by the share P
// of the pool still unsold. After a clear that left little of a pool, the next
// clears' STX rounded to little or nothing per unit: sellers lost their MIA for
// less than the price, and the STX stayed owed with nobody to claim it. The book
// now records each fill in plain micro-MIA and uSTX, so nothing is scaled and a
// fill costs a seller less than 1 uSTX.
const manifest = resolve(dirname(fileURLToPath(import.meta.url)), '../.build/book-real/Clarinet.toml');
const B = 'ccd015-redemption-book-mia-stx';
const PS = 100_000_000n, MIA = 1_000_000n, STX = 1_000_000n, M = 1_000_000n * MIA;
const u = Cl.uint;
const ok = (receipt: any) => {
  assert.equal(receipt.result.type, 'ok', cvToString(receipt.result));
  return receipt.result.value;
};

// `supply`: the MIA supply when par is set (97.9B gives mainnet's par, 204,249)
async function world(supply = 97_917_696_000n * MIA) {
  const sim = await initSimnet(manifest, true, { trackCoverage: false, trackCosts: false });
  const accounts = sim.getAccounts();
  const admin = accounts.get('deployer')!;
  const [alice, bob, caller] = [1, 2, 3].map((i) => accounts.get(`wallet_${i}`)!);
  const book = `${admin}.${B}`;
  const call = (fn: string, args: any[] = [], sender = caller) => sim.callPublicFn(B, fn, args, sender);
  const gov = (fn: string, args: any[] = []) => ok(sim.callPublicFn('mock-book-extension', fn, args, admin));
  const read = (fn: string, args: any[] = []) => sim.callReadOnlyFn(B, fn, args, admin).result as any;
  const num = (key: string) => read('get-info').value[key].value as bigint;
  const stx = (who: string) => sim.getAssetsMap().get('STX')?.get(who) ?? 0n;
  const pool = (t: number) => {
    const v = read('get-pool', [u(t)]).value;
    return Object.fromEntries(['mia', 'fills', 'sellers', 'owed', 'price-scaled'].map((k) => [k, v[k].value as bigint]));
  };
  const position = (who: string) => read('get-position', [Cl.principal(who)]).value.value.mia.value as bigint;
  const deposit = (who: string, t: number, amount: bigint) => {
    for (; amount > 0n; amount -= 10n * M) ok(call('deposit', [u(t), u(amount > 10n * M ? 10n * M : amount)], who));
  };
  const fundTo = (target: bigint, from = admin) => ok(sim.transferSTX(target - num('budget-ustx'), book, from));
  const clear = () => {
    const n = Number(num('closes-at') - BigInt(sim.burnBlockHeight));
    if (n > 0) sim.mineEmptyBurnBlocks(n);
    const r = ok(call('clear')).value;
    return { acquired: r.acquired.value as bigint, spent: r.spent.value as bigint };
  };
  const claim = (who: string) => { const before = stx(who); ok(call('claim', [], who)); return stx(who) - before; };
  ok(sim.callPublicFn('mock-mia', 'transfer', [u(supply), Cl.principal(admin), Cl.principal(caller), Cl.none()], admin));
  ok(sim.callPublicFn('mock-base-dao', 'set-extension', [Cl.contractPrincipal(admin, 'mock-book-extension'), Cl.bool(true)], admin));
  gov('set-min-deposit', [u(10_000n * MIA)]);
  gov('update-par');
  gov('set-paused', [Cl.bool(false)]);
  return { sim, accounts, book, alice, bob, call, num, pool, position, deposit, fundTo, clear, claim };
}

test('a small clear on a large pool that had almost sold out pays its sellers (it paid 0)', async () => {
  const w = await world();
  // Alice's 10M MIA sell down to about 0.01 MIA
  w.deposit(w.alice, 49, 10n * M);
  w.fundTo(10_416_599_989n);
  w.clear();
  w.claim(w.alice);
  assert.ok(w.pool(49).mia < MIA / 50n);
  w.deposit(w.bob, 49, 1_500n * M);
  const had = w.position(w.bob);
  w.fundTo(1_420_000n);
  const { spent } = w.clear();
  const paid = w.claim(w.bob);
  assert.ok(had - w.position(w.bob) > 1_363n * MIA, 'Bob sold MIA');
  assert.ok(spent - paid <= 1n, `spent ${spent}, Bob was paid ${paid}`);
});

test('a stub left by a partial fill cannot lock a pool\'s STX', async () => {
  const w = await world();
  w.deposit(w.alice, 49, 10n * M);
  w.fundTo(10_416_599_979n);
  w.clear();
  w.claim(w.alice);
  assert.ok(w.position(w.alice) < MIA, 'Alice is left with a stub under the 1 MIA a clear buys');
  w.deposit(w.bob, 49, 100n * M);
  for (let i = 0; i < 5; i++) { w.fundTo(1_041_614n); w.clear(); w.claim(w.bob); }
  ok(w.call('withdraw', [u(w.position(w.bob))], w.bob));
  ok(w.call('claim-for', [Cl.principal(w.alice)]));
  assert.equal(w.pool(49).sellers, 1n); // Alice's stub keeps the pool from being emptied
  assert.ok(w.pool(49).owed <= 6n, `${w.pool(49).owed} uSTX stay owed to nobody`); // 6 fills
});

test('STX earned over fills that each leave little is paid out (it crossed a rescale of P)', async () => {
  const w = await world();
  w.deposit(w.alice, 49, 10n * M);
  w.fundTo(10_416_599_989n);
  w.clear();
  w.deposit(w.bob, 49, 10n * M);
  w.fundTo(5_208_300_005n);
  w.clear();
  w.fundTo(3_564_889_693n);
  w.clear();
  for (const who of [w.alice, w.bob]) w.claim(who);
  assert.ok(w.num('owed-ustx') <= 6n, `${w.num('owed-ustx')} uSTX stay owed to nobody`); // 3 fills, 2 sellers
});

// An overflow would make every `clear` fail and leave the book frozen, or a seller
// unable to claim. The largest product is a position's MIA times the STX of a fill:
// all MIA times all STX is under 1e32, a uint128 holds 3.4e38. This clear spends
// about 50 times the par value of all MIA.
test('a clear that spends 495M STX on one pool does not overflow', async () => {
  const w = await world(99n * M); // with the mock's own 1M: par is 2 STX per MIA
  w.deposit(w.alice, 0, 250n * M);
  const wallets = [...w.accounts].filter(([name]) => /^wallet_[4-8]$/.test(name));
  wallets.forEach(([, from], i) => w.fundTo(99n * M * BigInt(i + 1), from));
  const { spent } = w.clear();
  assert.ok(spent > 494n * M, `spent ${spent}`);
  assert.ok(spent - w.claim(w.alice) <= 1n);
});
