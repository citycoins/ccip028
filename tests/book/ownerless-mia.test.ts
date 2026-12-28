import { test } from 'vitest';
import { fileURLToPath } from 'node:url';
import { dirname, resolve } from 'node:path';
import assert from 'node:assert/strict';
import { initSimnet } from '@stacks/clarinet-sdk';
import { Cl, cvToString } from '@stacks/transactions';

// The book with its production dust limits (tests/book/build.py): pools under
// 1 MIA are skipped and a budget under 1 STX buys nothing.
//
// Bounty mxy6oap1 #8: rounding left 1 MIA or more in a pool that no seller
// owned, and that MIA set the price for everyone. Emptying a pool when its last
// seller leaves is not enough: a seller who keeps 1 micro-MIA (mxv3m06w G), or
// one who sold out and has not claimed, keeps the pool from being empty. The book
// now records each fill instead of a running product, so a fill leaves less than
// 1 micro-MIA per seller to nobody, whoever is still in the pool.
const manifest = resolve(dirname(fileURLToPath(import.meta.url)), '../.build/book-real/Clarinet.toml');
const B = 'ccd015-redemption-book-mia-stx';
const PS = 100_000_000n, MIA = 1_000_000n, STX = 1_000_000n;
const u = Cl.uint;
const ceilDiv = (a: bigint, b: bigint) => (a + b - 1n) / b;
const ok = (receipt: any) => {
  assert.equal(receipt.result.type, 'ok', cvToString(receipt.result));
  return receipt.result.value;
};

async function world() {
  const sim = await initSimnet(manifest, true, { trackCoverage: false, trackCosts: false });
  const accounts = sim.getAccounts();
  const admin = accounts.get('deployer')!;
  const [alice, bob, caller, dave] = [1, 2, 3, 4].map((i) => accounts.get(`wallet_${i}`)!);
  const book = `${admin}.${B}`, vault = `${admin}.ccd016-swap-vault-mia-v2`;
  const call = (fn: string, args: any[] = [], sender = caller) => sim.callPublicFn(B, fn, args, sender);
  const gov = (fn: string, args: any[] = []) => sim.callPublicFn('mock-book-extension', fn, args, admin);
  const read = (fn: string, args: any[] = []) => sim.callReadOnlyFn(B, fn, args, admin).result as any;
  const num = (key: string) => read('get-info').value[key].value as bigint;
  const stx = (who: string) => sim.getAssetsMap().get('STX')?.get(who) ?? 0n;
  const miaOf = (who: string) => (sim.callReadOnlyFn('mock-mia', 'get-balance', [Cl.principal(who)], admin).result as any).value.value as bigint;
  const pool = (t: number) => {
    const v = read('get-pool', [u(t)]).value;
    return { mia: v.mia.value as bigint, sellers: v.sellers.value as bigint, price: v['price-scaled'].value as bigint };
  };
  const position = (who: string) => read('get-position', [Cl.principal(who)]).value?.value.mia.value as bigint | undefined;
  const fundTo = (target: bigint) => { const now = num('budget-ustx'); if (target > now) ok(sim.transferSTX(target - now, book, admin)); };
  const clear = () => {
    const n = Number(num('closes-at') - BigInt(sim.burnBlockHeight));
    if (n > 0) sim.mineEmptyBurnBlocks(n);
    return ok(call('clear')).value;
  };
  // mainnet's par (204,249) and the activation's minimum deposit
  ok(sim.callPublicFn('mock-mia', 'transfer', [u(97_917_696_000_000_000n), Cl.principal(admin), Cl.principal(caller), Cl.none()], admin));
  ok(sim.callPublicFn('mock-base-dao', 'set-extension', [Cl.contractPrincipal(admin, 'mock-book-extension'), Cl.bool(true)], admin));
  ok(gov('set-min-deposit', [u(10_000n * MIA)]));
  ok(gov('update-par'));
  ok(gov('set-paused', [Cl.bool(false)]));
  assert.equal(pool(0).price, 204_249n);

  // The steps that left 1.14 ownerless MIA in the pool after 22 of the 25 clears:
  // two clears that leave Alice little, then 100M MIA and 25 clears of 1 STX.
  const roundALot = () => {
    const p0 = pool(0).price;
    ok(call('deposit', [u(0), u(10_000_000n * MIA)], alice));
    fundTo(ceilDiv((pool(0).mia - 10n * MIA) * p0, PS));
    clear();
    ok(call('deposit', [u(0), u(10_000n * MIA)], alice));
    fundTo(ceilDiv((pool(0).mia - 10_020_000n) * p0, PS));
    clear();
    for (let i = 0; i < 10; i++) ok(call('deposit', [u(0), u(10_000_000n * MIA)], alice));
    for (let i = 0; i < 25; i++) {
      fundTo(STX);
      clear();
      const unowned = pool(0).mia - position(alice)!;
      assert.ok(unowned >= 0n && unowned <= 1n, `clear ${i}: ${unowned} ownerless micro-MIA`);
    }
    assert.equal(num('total-unowned-burned'), 0n, 'there was nothing to burn');
  };
  // Bob asks 51% of par for 10M MIA and the budget covers all of it at par
  const bobIsPaidHisPrice = () => {
    const before = stx(bob);
    ok(call('deposit', [u(49), u(10_000_000n * MIA)], bob));
    fundTo(ceilDiv(10_020_000n * MIA * pool(0).price, PS));
    assert.equal(clear()['price-scaled'].value, pool(49).price);
    ok(call('claim', [], bob));
    assert.equal(stx(bob) - before, (10_000_000n * MIA * pool(49).price) / PS);
  };
  const conserved = () => {
    let pools = 0n;
    for (let t = 0; t < 50; t++) pools += pool(t).mia;
    assert.equal(miaOf(book), pools + num('unowned-mia'));
  };
  return { sim, admin, alice, bob, dave, vault, call, read, num, pool, position, fundTo, clear, roundALot, bobIsPaidHisPrice, conserved };
}

test('ownerless MIA does not set the price when the last seller leaves; a 1 micro-MIA stub is refused', async function () {
    const w = await world();
    w.roundALot();
    // a withdrawal leaves nothing or at least min-deposit
    const refused = w.call('withdraw', [u(w.position(w.alice)! - 1n)], w.alice);
    assert.equal(cvToString(refused.result), '(err u15005)');
    ok(w.call('withdraw', [u(w.position(w.alice)!)], w.alice));
    assert.equal(w.pool(0).sellers, 0n);
    assert.equal(w.pool(0).mia, 0n);
    w.conserved();
    w.bobIsPaidHisPrice();
    w.conserved();
  });

test('ownerless MIA does not set the price while a sold-out seller has not claimed', async function () {
  const w = await world();
  ok(w.call('deposit', [u(0), u(10_000n * MIA)], w.dave));
  w.fundTo(ceilDiv(10_000n * MIA * w.pool(0).price, PS));
  w.clear();
  assert.equal(w.position(w.dave), 0n); // all sold, STX not claimed: still a seller
  w.roundALot();
  ok(w.call('withdraw', [u(w.position(w.alice)!)], w.alice));
  assert.equal(w.pool(0).sellers, 1n);
  w.bobIsPaidHisPrice();
  ok(w.call('claim', [], w.dave));
  assert.deepEqual([w.pool(0).sellers, w.pool(0).mia], [0n, 0n]);
  w.conserved();
});

// Wallets put exact post-conditions on what the book sends: the last seller's
// withdrawal must not move the pool's leftovers along with it.
test('a last withdrawal moves exactly the seller\'s MIA out of the book', async function () {
  const w = await world();
  let leftovers = 0;
  for (const [t, amount, budget] of [[0, 50_000n, 20n], [5, 123_457n, 77n], [12, 1_000_000n, 500n], [20, 3_333_333n, 1_000n], [30, 75_000n, 33n], [49, 9_999_999n, 2_500n]] as const) {
    // three sellers: one alone owns all of the pool, so nothing would be left over
    ok(w.call('deposit', [u(t), u(amount * MIA)], w.alice));
    for (const who of [w.bob, w.dave]) ok(w.call('deposit', [u(t), u(10_001n * MIA + 7n)], who));
    w.fundTo(budget * STX);
    w.clear();
    for (const who of [w.bob, w.dave]) ok(w.call('withdraw', [u(w.position(who)!)], who));
    const mine = w.position(w.alice)!;
    const r = w.call('withdraw', [u(mine)], w.alice);
    ok(r);
    assert.deepEqual(r.events.filter((e: any) => e.event.startsWith('ft_')).map((e: any) => [e.event, e.data.amount]), [['ft_transfer_event', String(mine)]]);
    if (w.num('unowned-mia') > 0n) leftovers += 1;
    w.conserved();
  }
  assert.ok(leftovers > 0, 'some of these pools had a leftover');
});

test('a clear buys nothing under 1 STX, and preview-clear counts the vault\'s STX', async function () {
  const w = await world();
  ok(w.call('deposit', [u(10), u(10_000n * MIA)], w.dave));
  w.fundTo(STX - 1n);
  assert.equal(w.read('preview-clear').value['clearing-pool'].type, 'none');
  assert.equal(w.clear().acquired.value, 0n);
  // one more micro-STX, waiting in the vault
  ok(w.sim.transferSTX(1n, w.vault, w.admin));
  const preview = w.read('preview-clear').value;
  assert.equal(preview.budget.value, STX);
  const cleared = w.clear();
  assert.ok(cleared.acquired.value > 0n);
  assert.equal(cleared.acquired.value, preview.acquired.value);
  assert.equal(cleared['price-scaled'].value, w.pool(10).price);
});
