import { test } from 'vitest';
import { fileURLToPath } from 'node:url';
import { dirname, resolve } from 'node:path';
import assert from 'node:assert/strict';
import { initSimnet } from '@stacks/clarinet-sdk';
import { Cl, cvToString } from '@stacks/transactions';

const testDir = dirname(fileURLToPath(import.meta.url));
const bookManifest = resolve(testDir, '../.build/harness/Clarinet.toml');
const B = 'ccd015-redemption-book-mia-stx';
const PS = 100_000_000n;
const u = Cl.uint;

const ok = (receipt: any) => {
  assert.equal(receipt.result.type, 'ok', cvToString(receipt.result));
  return receipt.result.value;
};
const err = (receipt: any, code: number) => assert.equal(cvToString(receipt.result), `(err u${code})`);

// The reporter's title and steps. They were written for the P/S accounting of
// bd92d95 (P, the unsold share of a deposit, rounded down at every fill); the
// book now records each fill instead, so step 3 leaves no ownerless MIA at all.
test('ccd015 PR #14 @ bd92d95: <=100M MIA multi-clear P-floor truncation leaves >=1 MIA in a sellerless pool, lifting uniform clearing price to par (+96% DAO budget drain), breaking invariant-no-stranded-stx, and permanently locking STX on pause + dao-recall-stx', async () => {
  const sim = await initSimnet(bookManifest, true, { trackCoverage: false, trackCosts: false });
  const accounts = sim.getAccounts();
  const admin = accounts.get('deployer')!;
  const alice = accounts.get('wallet_1')!;
  const bob = accounts.get('wallet_2')!;
  const caller = accounts.get('wallet_3')!;
  const book = `${admin}.${B}`;

  const call = (fn: string, args: any[] = [], sender = caller) => sim.callPublicFn(B, fn, args, sender);
  const gov = (fn: string, args: any[] = []) => sim.callPublicFn('mock-book-extension', fn, args, admin);
  const read = (fn: string, args: any[] = []) => sim.callReadOnlyFn(B, fn, args, admin).result as any;
  const info = () => read('get-info').value;
  const num = (key: string) => info()[key].value as bigint;
  const pool = (t: number) => {
    const v = read('get-pool', [u(t)]).value;
    return {
      mia: v.mia.value as bigint,
      sellers: v.sellers.value as bigint,
      owed: v.owed.value as bigint,
      price: v['price-scaled'].value as bigint,
    };
  };
  const mineToClose = () => {
    const n = Number(num('closes-at') - BigInt(sim.burnBlockHeight));
    if (n > 0) sim.mineEmptyBurnBlocks(n);
  };
  const fundTo = (target: bigint) => {
    const now = num('budget-ustx');
    if (target > now) ok(sim.transferSTX(target - now, book, admin));
  };

  // Seed mock-mia total supply so `update-par` commits mainnet-scale par (u204249)
  ok(sim.callPublicFn('mock-mia', 'transfer', [u(97_917_696_000_000_000n), Cl.principal(admin), Cl.principal(caller), Cl.none()], admin));

  // Initialize book identically to ccip028-activate-mia-fair-redemption (min-deposit = 10,000 MIA)
  ok(sim.callPublicFn('mock-base-dao', 'set-extension', [Cl.contractPrincipal(admin, 'mock-book-extension'), Cl.bool(true)], admin));
  ok(gov('set-min-deposit', [u(10_000_000_000n)]));
  ok(gov('update-par'));
  ok(gov('set-paused', [Cl.bool(false)]));

  const p0 = pool(0).price;
  const p49 = pool(49).price;
  const ceilDiv = (a: bigint, b: bigint) => (a + b - 1n) / b;

  // 1. Two small setup clears (they brought Pool 0's P to u1000918439, where it rounded most)
  ok(call('deposit', [u(0), u(10_000_000_000_000n)], alice));
  fundTo(ceilDiv((pool(0).mia - 10_000_000n) * p0, PS));
  mineToClose();
  ok(call('clear'));

  ok(call('deposit', [u(0), u(10_000_000_000n)], alice));
  fundTo(ceilDiv((pool(0).mia - 10_020_000n) * p0, PS));
  mineToClose();
  ok(call('clear'));

  // 2. Alice deposits 100M MIA (10 x 10M MIA, <= MAX_PER_TRANSACTION) into Pool 0
  for (let i = 0; i < 10; i++) ok(call('deposit', [u(0), u(10_000_000_000_000n)], alice));

  // 3. 11 tiny 1-uSTX clears (each spends u0 uSTX!); each truncated P by 1
  const oneMicroMiaBudget = ceilDiv(1n * p0, PS); // u1 uSTX
  for (let k = 0; k < 11; k++) {
    fundTo(oneMicroMiaBudget);
    mineToClose();
    ok(call('clear'));
  }

  // 4. Alice withdraws 100% of her MIA -> sellers = u0, position deleted; u1093613 ownerless micro-MIA stayed
  const aliceCompoundedMia = read('get-position', [Cl.principal(alice)]).value.value.mia.value as bigint;
  ok(call('withdraw', [u(aliceCompoundedMia)], alice));
  assert.equal(read('get-position', [Cl.principal(alice)]).type, 'none');
  assert.equal(pool(0).sellers, 0n);
  console.log('ATTACK8 pool0 after alice leaves:', pool(0));
  assert.equal(pool(0).mia, 0n); // fixed: nothing stays
  assert.equal(num('unowned-mia'), 0n); // she was alone, so all of the pool was hers

  // 5. Bob deposits 10M MIA in Pool 49 (51% par); fund budget covering 10,000,002 MIA at par and clear
  ok(call('deposit', [u(49), u(10_000_000_000_000n)], bob));
  fundTo(ceilDiv(10_000_002_000_000n * p0, PS));
  mineToClose();
  const clearRes = ok(call('clear')).value;

  ok(call('claim', [], bob));
  assert.equal(read('get-position', [Cl.principal(bob)]).type, 'none');

  // 6. DAO sunsets the book: pause + recall unspent STX budget
  ok(sim.callPublicFn('mock-base-dao', 'set-extension', [Cl.principal(admin), Cl.bool(true)], admin));
  ok(gov('set-paused', [Cl.bool(true)]));
  ok(call('dao-recall-stx', [], admin));
  err(call('dao-recall-stx', [], admin), 15010); // ERR_NO_BUDGET
  err(call('deposit', [u(0), u(10_000_000_000n)], alice), 15007); // ERR_PAUSED

  const s0After = pool(0);
  const bookStxLeft = sim.getAssetsMap().get('STX')?.get(book) ?? 0n;

  console.log('ATTACK8 price', clearRes['price-scaled'].value, 'p49', p49, 'p0', p0, 'pool0 end', s0After, 'book stx', bookStxLeft);
  assert.equal(clearRes['price-scaled'].value, p49);
  assert.ok(s0After.sellers > 0n || s0After.owed === 0n);
  assert.equal(bookStxLeft, 0n);
});
