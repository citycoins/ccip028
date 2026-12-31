import { test } from 'vitest';
import { fileURLToPath } from 'node:url';
import { dirname, resolve } from 'node:path';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import assert from 'node:assert/strict';
import { initSimnet } from '@stacks/clarinet-sdk';
import { Cl, cvToString } from '@stacks/transactions';
import { track } from '../lib/coverage';

const testDir = dirname(fileURLToPath(import.meta.url));
const bookManifest = resolve(testDir, '../.build/harness/Clarinet.toml');
const B = 'ccd015-redemption-book-mia-stx';
const PS = 100_000_000n; // PAR_SCALE
const u = Cl.uint;

async function world() {
  const sim = await initSimnet(bookManifest, true, { trackCoverage: true, trackCosts: process.env.TEST_COSTS === '1' });
  track(sim, 'book');
  const accounts = sim.getAccounts();
  const admin = accounts.get('deployer')!;
  const book = `${admin}.${B}`;
  const w: any = {
    sim, accounts, admin, book,
    alice: accounts.get('wallet_1')!, bob: accounts.get('wallet_2')!, carol: accounts.get('wallet_3')!, dave: accounts.get('wallet_4')!,
    call: (fn: string, args: any[] = [], sender = accounts.get('wallet_1')!) => sim.callPublicFn(B, fn, args, sender),
    gov: (fn: string, args: any[] = []) => sim.callPublicFn('mock-book-extension', fn, args, admin),
    seller: (i: number, fn: string, args: any[] = []) => sim.callPublicFn(`mock-book-seller-${i}`, fn, args, admin),
    sellerId: (i: number) => `${admin}.mock-book-seller-${i}`,
    read: (fn: string, args: any[] = []) => sim.callReadOnlyFn(B, fn, args, admin).result as any,
    h: () => BigInt(sim.burnBlockHeight),
    stx: (who: string) => sim.getAssetsMap().get('STX')?.get(who) ?? 0n,
    mia: (who: string) => (sim.callReadOnlyFn('mock-mia', 'get-balance', [Cl.principal(who)], admin).result as any).value.value as bigint,
  };
  w.info = () => w.read('get-info').value;
  w.num = (key: string) => w.info()[key].value as bigint;
  w.mineTo = (height: bigint) => { const n = Number(height - w.h()); if (n > 0) sim.mineEmptyBurnBlocks(n); };
  w.position = (who: string) => {
    const p = w.read('get-position', [Cl.principal(who)]);
    if (p.type === 'none') return null;
    const v = p.value.value;
    eq(v['fills-left'].value, 0n); // nobody here is more than 50 fills behind (see fill-records.test.ts)
    return { pool: v.pool.value, mia: v.mia.value, ustx: v.ustx.value };
  };
  w.pool = (t: number) => {
    const v = w.read('get-pool', [u(t)]).value;
    return { mia: v.mia.value, fills: v.fills.value, sellers: v.sellers.value, owed: v.owed.value, price: v['price-scaled'].value };
  };
  // top the book's budget (balance minus owed) up to exactly `target`
  w.fundTo = (target: bigint) => { const now = w.num('budget-ustx'); if (target > now) ok(sim.transferSTX(target - now, book, admin)); };
  return w;
}

function ok(receipt: any) {
  assert.equal(receipt.result.type, 'ok', cvToString(receipt.result));
  return receipt.result.value;
}
const err = (receipt: any, code: number) => assert.equal(cvToString(receipt.result), `(err u${code})`);
const eq = (actual: any, expected: any) => assert.equal(actual, expected);
// smallest budget whose clear buys exactly `amount` micro-MIA at `price` (price >= PAR_SCALE)
const budgetFor = (amount: bigint, price: bigint) => (amount * price + PS - 1n) / PS;

test('ccd015 pool book: epochs, freeze, uniform-price clearing, claims and the coverage gate', async function () {
  const w = await world();
  const { sim, admin, alice, bob, carol, dave, call, gov, seller, sellerId, read, h } = w;

  // ---- authority and the closed book before the first par ------------------
  err(sim.callReadOnlyFn(B, 'is-dao-or-extension', [], alice), 15000);
  ok(call('callback', [Cl.principal(alice), Cl.buffer(new Uint8Array())]));
  err(call('set-paused', [Cl.bool(true)]), 15000);
  err(call('set-min-deposit', [u(1)]), 15000);
  err(call('update-par'), 15000);
  err(call('dao-recall-stx'), 15000);
  ok(sim.callPublicFn('mock-base-dao', 'set-extension', [Cl.contractPrincipal(admin, 'mock-book-extension'), Cl.bool(true)], admin));
  ok(gov('set-paused', [Cl.bool(false)]));
  eq(w.num('closes-at'), 0n); // no epoch yet: an unpause sets no close
  err(gov('set-min-deposit', [u(0)]), 15001);
  ok(gov('set-min-deposit', [u(10)]));
  err(call('deposit', [u(0), u(100)]), 15011);
  err(call('clear'), 15011);
  eq(read('is-frozen').type, 'false');
  eq(read('preview-clear').value['clearing-pool'].type, 'none');
  eq(read('get-par-ustx', [u(1)]).value, 0n);

  // ---- the first par opens epoch 1 for a full week ---------------------------
  const h0 = h();
  ok(gov('update-par'));
  eq(w.num('epoch'), 1n);
  let closesAt = w.num('closes-at');
  eq(closesAt, h0 + 1008n);
  sim.mineEmptyBurnBlocks(1); // in the same block, a new week would end at the same close
  ok(gov('update-par')); // a refresh does not move the close
  eq(w.num('closes-at'), closesAt);
  const par = read('get-par-scaled').value as bigint;
  eq(read('get-par-ustx-per-1m-mia').value, 10n ** 12n * par / PS);
  const price = (t: number) => par * (10000n - BigInt(t) * 100n) / 10000n;
  eq(w.pool(10).price, price(10));
  assert.ok(price(49) >= PS, 'fixture par prices a micro-MIA at 1 uSTX or more');

  // ---- deposits ---------------------------------------------------------------
  err(call('deposit', [u(50), u(100)]), 15030);
  err(call('deposit', [u(1), u(0)]), 15001);
  err(call('deposit', [u(1), u(10_000_000_000_001)]), 15001); // over 10M MIA in one deposit
  eq(read('pool-price', [u(50)]).value, 0n);
  err(call('deposit', [u(1), u(5)]), 15005);
  ok(gov('set-paused', [Cl.bool(true)]));
  err(call('deposit', [u(10), u(100)]), 15007);
  err(call('move', [u(10)]), 15007);
  err(call('clear'), 15007);
  ok(gov('set-paused', [Cl.bool(false)]));
  eq(w.num('closes-at'), closesAt); // the close was already more than two days away
  eq(cvToString(ok(call('deposit', [u(10), u(2100)], alice))), 'u2100');
  ok(seller(0, 'deposit', [u(10), u(2000)]));
  ok(call('deposit', [u(30), u(1000)], bob));
  ok(call('deposit', [u(49), u(1000)], carol));
  eq(w.mia(w.book), 6100n);
  err(call('deposit', [u(11), u(100)], alice), 15033);
  // withdrawals while the epoch is open
  err(call('withdraw', [u(0)], alice), 15001);
  err(call('withdraw', [u(1)], dave), 15002);
  err(call('withdraw', [u(99999)], alice), 15001);
  eq(cvToString(ok(call('withdraw', [u(100)], alice))), 'u2000');
  // a withdrawal leaves nothing or at least min-deposit: no stub position
  err(call('withdraw', [u(1995)], alice), 15005);
  // moves while open go anywhere
  err(call('move', [u(50)], alice), 15030);
  err(call('move', [u(10)], dave), 15002);
  err(call('move', [u(10)], alice), 15034);
  ok(call('move', [u(20)], bob));
  ok(call('move', [u(30)], bob));
  err(call('claim', [], dave), 15002);
  eq(cvToString(ok(call('claim', [], alice))), 'u0');
  err(call('clear'), 15032);
  eq(w.pool(10).mia, 4000n);
  const pools = read('get-pools').value;
  eq(pools.length, 50);
  eq(pools[49 - 10].value, 4000n); // cheapest pool first
  eq(pools[0].value, 1000n);

  // ---- the freeze: deposits and cheaper moves only ---------------------------
  w.mineTo(closesAt - 144n);
  eq(read('is-frozen').type, 'true');
  eq(w.info().frozen.type, 'true');
  err(call('withdraw', [u(1)], alice), 15031);
  err(call('move', [u(9)], alice), 15031);
  ok(seller(1, 'deposit', [u(20), u(1000)]));
  // a move sends the MIA to the owner and back, so an owner contract that
  // allows no MIA out cannot be moved (as a wallet's post-condition would)
  err(seller(1, 'move', [u(40), u(0)]), 0);
  err(seller(1, 'move', [u(40), u(999)]), 0);
  const mv = seller(1, 'move', [u(40), u(1000)]);
  ok(mv);
  eq(mv.events.filter((e: any) => e.event === 'ft_transfer_event').length, 2);
  eq(w.pool(40).mia, 1000n);
  err(seller(1, 'move', [u(39), u(1000)]), 15031);
  // paused, a seller may leave even in the freeze
  ok(gov('set-paused', [Cl.bool(true)]));
  eq(cvToString(ok(seller(1, 'withdraw', [u(1000)]))), 'u0');
  eq(w.position(sellerId(1)), null);
  eq(w.pool(40).mia, 0n);
  // an unpause gives at least a day open plus the freeze before the close
  ok(gov('set-paused', [Cl.bool(false)]));
  closesAt = w.num('closes-at');
  eq(closesAt, h() + 288n);
  eq(read('is-frozen').type, 'false');

  // ---- clearing: cheapest first, one price, the clearing pool pro-rata -------
  // carol (49) and bob (30) fill completely; pool 10 (alice, seller 0) shares
  // what is left; everyone is paid pool 10's price.
  w.fundTo(4000n * price(10) / PS);
  const preview = read('preview-clear').value;
  eq(preview['clearing-pool'].value.value, 10n);
  eq(preview.acquired.value, 4000n);
  eq(preview['price-scaled'].value, price(10));
  w.mineTo(closesAt);
  const cleared = ok(call('clear', [], dave));
  eq(cleared.value.acquired.value, 4000n);
  eq(cleared.value.spent.value, 4000n * price(10) / PS);
  eq(cleared.value['price-scaled'].value, price(10));
  const paid = 1000n * price(10) / PS;
  // all 4,000 fit under the developers' cap (4,500 at test scale): they go to
  // the developer-pay contract, none is burned
  const devPay = `${admin}.ccd015-dev-pay-mia`;
  const payDevs = () => sim.callPublicFn('ccd015-dev-pay-mia', 'pay-devs', [], dave);
  const burned = () => sim.callReadOnlyFn('mock-mia', 'get-burned', [], admin).result.value as bigint;
  eq(read('get-info').value['total-burned-mia'].value, 0n);
  eq(read('get-info').value['total-to-dev-mia'].value, 4000n);
  eq(burned(), 0n);
  eq(w.mia(devPay), 4000n);
  eq((sim.callReadOnlyFn('ccd015-dev-pay-mia', 'get-info', [], admin).result as any).value.held.value, 4000n);
  err(payDevs(), 15016); // not vested yet
  eq(w.num('owed-ustx'), 4n * paid);
  eq(w.num('budget-ustx'), 0n);
  eq(w.num('epoch'), 2n);
  eq(w.num('closes-at'), h() + 1008n);
  eq(w.mia(w.book), 2000n); // the 2,000 unsold; the 4,000 bought left for the developer-pay contract
  assert.deepEqual(w.position(carol), { pool: 49n, mia: 0n, ustx: paid });
  assert.deepEqual(w.position(bob), { pool: 30n, mia: 0n, ustx: paid });
  assert.deepEqual(w.position(alice), { pool: 10n, mia: 1000n, ustx: paid });
  assert.deepEqual(w.position(sellerId(0)), { pool: 10n, mia: 1000n, ustx: paid });
  // one fill recorded in each pool the clear reached
  assert.deepEqual([49, 30, 10, 9].map((t) => w.pool(t).fills), [1n, 1n, 1n, 0n]);
  err(call('clear'), 15032);

  // claims
  let before = w.stx(bob);
  eq(cvToString(ok(call('claim', [], bob))), `u${paid}`);
  eq(w.stx(bob) - before, paid);
  eq(w.position(bob), null);
  // anyone may claim for a seller (a claim bot): the STX goes to the owner,
  // owners without a position are skipped
  before = w.stx(alice);
  const daveBefore = w.stx(dave);
  eq(cvToString(ok(call('claim-many', [Cl.list([Cl.principal(alice), Cl.principal(dave)])], dave))), `u${paid}`);
  eq(w.stx(alice) - before, paid);
  eq(w.stx(dave), daveBefore);
  assert.deepEqual(w.position(alice), { pool: 10n, mia: 1000n, ustx: 0n });
  err(call('claim-for', [Cl.principal(dave)], alice), 15002);

  // the DAO recalls only the budget; unclaimed proceeds stay for the sellers
  ok(sim.transferSTX(5000n, w.book, admin));
  ok(sim.callPublicFn('mock-base-dao', 'set-extension', [Cl.principal(admin), Cl.bool(true)], admin));
  const mining = 'ST3NBRSFKX28FQ2ZJ1MAKX58HKHSDGNV5N7R21XCP';
  const rewards = `${admin}.mock-treasury`;
  const miningBefore = w.stx(mining), rewardsBefore = w.stx(rewards);
  const recalled = ok(call('dao-recall-stx', [], admin));
  eq(recalled.value.payload.value.amount.value, 5000n);
  eq(recalled.value.payload.value.to.value, rewards);
  eq(w.stx(rewards), rewardsBefore + 5000n);
  eq(w.stx(mining), miningBefore); // par's backing never changes
  eq(w.stx(w.book), 2n * paid);
  err(call('dao-recall-stx', [], admin), 15010);
  before = w.stx(sellerId(0));
  eq(cvToString(ok(call('claim-for', [Cl.principal(sellerId(0))], dave))), `u${paid}`);
  eq(w.stx(sellerId(0)) - before, paid);

  // ---- epoch 2: the next pool does not fit, so the cheaper pool clears -------
  // carol's position is sold out: she may deposit
  // anywhere, and her earlier proceeds are paid on the way
  err(call('move', [u(48)], carol), 15002); // nothing unsold to move
  before = w.stx(carol);
  ok(call('deposit', [u(48), u(1000)], carol));
  eq(w.stx(carol) - before, paid);
  ok(call('deposit', [u(30), u(1000)], bob));
  // 1000 at pool 48 fits; pool 30 at its price covers less than the 1000 already bought
  const budget2 = 1000n * price(48) / PS + 1000n * price(30) / PS / 5n;
  w.fundTo(budget2);
  w.mineTo(w.num('closes-at'));
  let r = ok(call('clear'));
  eq(r.value.acquired.value, 1000n);
  eq(r.value['price-scaled'].value, price(48));
  eq(w.num('budget-ustx'), budget2 - 1000n * price(48) / PS);
  // the cap fills: 500 more for the developers, the other 500 are burned
  eq(w.info()['total-burned-mia'].value, 500n);
  eq(burned(), 500n);
  eq(w.mia(devPay), 4500n);
  eq(w.info()['total-to-dev-mia'].value, 4500n);
  // vested: anyone pays the developers, half each; the book is not involved
  const devs = ['SP3PG1594FP1PS252REV00W2SB08VQ0PTZRJ872SG', 'SP3ESHH5K4RDSN7Z0CE1X4S674FT85HZW7DAR1HT0'];
  const bookMia = w.mia(w.book);
  ok(payDevs());
  for (const dev of devs) eq(w.mia(dev), 2250n);
  eq(w.mia(devPay), 0n);
  eq(w.mia(w.book), bookMia);
  err(payDevs(), 15017); // nothing left to pay
  // MIA sent straight to it is paid out too; a single micro-MIA waits
  ok(sim.callPublicFn('mock-mia', 'transfer', [u(1), Cl.principal(dave), Cl.principal(devPay), Cl.none()], dave));
  err(payDevs(), 15017);
  ok(sim.callPublicFn('mock-mia', 'transfer', [u(2), Cl.principal(dave), Cl.principal(devPay), Cl.none()], dave));
  ok(payDevs());
  eq(w.mia(devs[0]), 2251n);
  eq(w.mia(devs[1]), 2252n);

  // ---- epoch 3: the budget left covers part of pool 30 -----------------------
  const left = w.num('budget-ustx');
  w.mineTo(w.num('closes-at'));
  r = ok(call('clear'));
  eq(r.value.acquired.value, left * PS / price(30));
  eq(r.value['price-scaled'].value, price(30));
  // the cap is used up: everything bought is burned
  eq(burned(), 500n + (r.value.acquired.value as bigint));

  // ---- epoch 4: a budget too small for one micro-MIA buys nothing -----------
  w.fundTo(price(30) / PS - 1n);
  w.mineTo(w.num('closes-at'));
  r = ok(call('clear'));
  eq(r.value.acquired.value, 0n);
  eq(r.value['price-scaled'].value, 0n);
  eq(w.num('epoch'), 5n);

  // ---- deep partial fills: each epoch buys all but one micro-MIA of pool 45 ---
  // (it is empty before, and every cheaper pool is too). A seller's share does
  // not depend on what the pool went through before they joined.
  const P45 = price(45);
  ok(seller(2, 'deposit', [u(45), u(10_000_000_000)]));
  const fillAllButOne = () => {
    const q = w.pool(45).mia;
    w.fundTo(budgetFor(q - 1n, P45));
    w.mineTo(w.num('closes-at'));
    eq(ok(call('clear')).value.acquired.value, q - 1n);
  };
  fillAllButOne();
  eq(w.position(sellerId(2))!.mia, 1n); // alone in the pool: the micro-MIA left is theirs
  for (let round = 0; round < 6; round++) {
    const had = w.stx(sellerId(3));
    ok(seller(3, 'deposit', [u(45), u(10_000_000_000)]));
    const earned = w.stx(sellerId(3)) - had;
    // all of last round's deposit sold but for their part of the micro-MIA left
    const worth = (mia: bigint) => mia * P45 / PS;
    if (round > 0) assert.ok(earned <= worth(10_000_000_000n) && earned >= worth(9_999_999_999n) - 1n, `round ${round}: ${earned}`);
    fillAllButOne();
  }
  eq(w.pool(45).fills, 7n);
  eq(w.position(sellerId(2))!.mia, 0n); // their share of the last micro-MIA rounds to nothing
  assert.ok(w.position(sellerId(2))!.ustx > 0n);
  eq(w.position(sellerId(3))!.mia, 0n);
  eq(w.num('unowned-mia'), 0n); // still in the pool: two sellers are
  for (const i of [2, 3]) {
    const owed = w.position(sellerId(i))!.ustx;
    before = w.stx(sellerId(i));
    ok(seller(i, 'claim'));
    eq(w.stx(sellerId(i)) - before, owed);
    eq(w.position(sellerId(i)), null);
  }
  // the last of the two took the pool's crumbs out, which nobody owned
  assert.deepEqual([w.pool(45).mia, w.pool(45).sellers, w.pool(45).owed, w.num('unowned-mia')], [0n, 0n, 0n, 1n]);

  // ---- the last seller out leaves a rounding leftover: the next clear burns it
  ok(seller(5, 'deposit', [u(45), u(1001)]));
  ok(seller(6, 'deposit', [u(45), u(1000)]));
  w.fundTo(budgetFor(1000n, P45));
  w.mineTo(w.num('closes-at'));
  eq(ok(call('clear')).value.acquired.value, 1000n);
  eq(w.num('total-unowned-burned'), 1n); // the crumb above
  for (const i of [5, 6]) ok(seller(i, 'withdraw', [u(w.position(sellerId(i))!.mia)]));
  assert.deepEqual([w.pool(45).mia, w.num('unowned-mia')], [0n, 1n]);
  const unownedBurned = w.num('total-unowned-burned');
  w.mineTo(w.num('closes-at'));
  ok(call('clear'));
  assert.deepEqual([w.num('unowned-mia'), w.num('total-unowned-burned')], [0n, unownedBurned + 1n]);

  // ---- more than 50 fills behind: claim first, until none is left ------------
  ok(seller(7, 'deposit', [u(45), u(100_000)]));
  for (let i = 0; i < 51; i++) {
    w.fundTo(budgetFor(1000n, P45));
    w.mineTo(w.num('closes-at'));
    eq(ok(call('clear')).value.acquired.value, 1000n);
  }
  const behind = () => read('get-position', [Cl.principal(sellerId(7))]).value.value;
  eq(behind()['fills-left'].value, 1n);
  err(seller(7, 'withdraw', [u(behind().mia.value)]), 15037);
  eq(cvToString(ok(call('claim-for', [Cl.principal(sellerId(7))]))), `u${50n * 1000n * P45 / PS}`);
  eq(behind()['fills-left'].value, 0n);
  eq(behind().mia.value, 49_000n);
  eq(cvToString(ok(seller(7, 'withdraw', [u(49_000)]))), 'u0');
  assert.deepEqual([w.pool(45).mia, w.pool(45).sellers, w.pool(45).owed], [0n, 0n, 0n]);

  // ---- the smallest par is 2: every pool still has a price ------------------
  ok(seller(4, 'deposit', [u(49), u(100_000_000)]));
  const treasury = read('get-treasury-balance').value as bigint;
  // mint MIA until par rounds to `par` (the mock mints a short sender's transfer)
  const mintToPar = (par: bigint) => {
    const supply = read('get-mia-total-supply').value as bigint;
    ok(sim.callPublicFn('mock-mia', 'transfer', [u(treasury * PS / par - supply - 1_000_000_000_000n), Cl.principal(dave), Cl.principal(carol), Cl.none()], dave));
    eq(read('calculate-par').value.value, par);
  };
  mintToPar(2n);
  ok(gov('update-par'));
  eq(w.pool(0).price, 2n);
  eq(w.pool(49).price, 1n);
  w.fundTo(1n);
  w.mineTo(w.num('closes-at'));
  const smallBudget = w.num('budget-ustx'), smallPreview = read('preview-clear').value;
  const smallClear = ok(call('clear')).value;
  eq(smallClear.acquired.value, smallPreview.acquired.value);
  assert.ok(smallClear.spent.value > 0n && smallClear.spent.value <= smallBudget, 'a clear stays within the budget');
  // at 1, pools 1 to 49 would be free and `clear` would overspend: refused
  mintToPar(1n);
  err(gov('update-par'), 15012);
  eq(read('get-par-scaled').value, 2n);

  // ---- the clear pulls the vault's STX in first ------------------------------
  // STX waiting in the vault is in the budget of whoever clears: nobody can
  // close an epoch on a starved budget while it waits
  const vault = `${admin}.ccd016-swap-vault-mia-v2`;
  ok(sim.transferSTX(5_000n, vault, admin));
  w.mineTo(w.num('closes-at'));
  const budgetBefore = w.num('budget-ustx');
  const fueledPreview = read('preview-clear').value; // counts the vault's STX
  eq(fueledPreview.budget.value, budgetBefore + 5_000n);
  const fueledClear = ok(call('clear', [], dave)).value;
  eq(fueledPreview.acquired.value, fueledClear.acquired.value);
  eq(w.stx(vault), 0n);
  eq(w.num('budget-ustx'), budgetBefore + 5_000n - fueledClear.spent.value);

  // ---- par guards: no backing, then a snapshot that rounds to zero -----------
  const wallet8 = w.accounts.get('wallet_8'), faucet = w.accounts.get('faucet');
  ok(sim.transferSTX(w.stx(wallet8), admin, wallet8));
  ok(sim.transferSTX(w.stx(faucet), admin, faucet));
  eq(read('get-treasury-balance').value, 0n);
  eq(read('calculate-par').type, 'none');
  err(gov('update-par'), 15012);
  ok(sim.transferSTX(1n, wallet8, admin));
  eq(read('calculate-par').value.value, 0n);
  err(gov('update-par'), 15012);

  // ---- coverage gate ----------------------------------------------------------
  const sourcePath = resolve(testDir, '../../contracts/extensions/ccd015-redemption-book-mia-stx.clar');
  const source = readFileSync(sourcePath, 'utf8');
  const sourceSha256 = createHash('sha256').update(source).digest('hex');
  const report = sim.collectReport(false, '');
  const record = report.coverage.split('end_of_record').find((entry: string) => entry.includes('/ccd015-redemption-book-mia-stx.clar'));
  assert.ok(record, 'book coverage record is present');
  const functions = new Map([...record.matchAll(/^FNDA:(\d+),(.+)$/gm)].map(match => [match[2], Number(match[1])]));
  const publicNames = [...source.matchAll(/^\(define-(?:public|read-only)\s+\(([a-zA-Z0-9!?-]+)/gm)].map(match => match[1]);
  const missedPublic = publicNames.filter(name => !functions.has(name) || functions.get(name) === 0);
  assert.deepEqual(missedPublic, [], 'every public and read-only function has a hit');
  const lcov = record.replace(/^SF:.*$/m, 'SF:contracts/extensions/ccd015-redemption-book-mia-stx.clar') + 'end_of_record\n';
  const lineCounts = [...lcov.matchAll(/^DA:(\d+),(\d+)$/gm)].map(match => Number(match[2]));
  const lineTotal = lineCounts.length;
  const lineHits = lineCounts.filter(hits => hits > 0).length;
  const branchTotal = Number(lcov.match(/^BRF:(\d+)$/m)?.[1] ?? 0);
  const branchHits = Number(lcov.match(/^BRH:(\d+)$/m)?.[1] ?? 0);
  const functionTotal = Number(lcov.match(/^FNF:(\d+)$/m)?.[1] ?? 0);
  const functionHits = Number(lcov.match(/^FNH:(\d+)$/m)?.[1] ?? 0);
  const uncoveredBranches = [...lcov.matchAll(/^BRDA:(\d+),\d+,\d+,(?:0|-)$/gm)].map(match => Number(match[1]));
  const uncoveredLines = [...lcov.matchAll(/^DA:(\d+),0$/gm)].map(match => Number(match[1]));
  const results = resolve(testDir, '../.build/reports');
  mkdirSync(results, { recursive: true });
  writeFileSync(resolve(results, 'book.lcov'), report.coverage); // with the developer pay; collecting resets the counts
  writeFileSync(resolve(results, 'book.json'), JSON.stringify({
    sourceSha256, status: 'passed',
    publicFunctions: publicNames.length, publicFunctionsHit: publicNames.length,
    lineHits, lineTotal, branchHits, branchTotal, functionHits, functionTotal, uncoveredBranches, uncoveredLines,
  }, null, 2) + '\n');
  assert.deepEqual(uncoveredLines, [], 'every book line has a hit');
  assert.equal(branchHits, branchTotal, `every book branch has a hit (missed at lines ${uncoveredBranches})`);
  assert.equal(functionHits, functionTotal, 'every instrumented book function has a hit');
});

test('no capacity to fill and no exit at the close: 51 sellers in one pool, the freeze, the clear', async function () {
  const w = await world();
  const { sim, admin, alice, call, seller, sellerId, read } = w;
  ok(sim.callPublicFn('mock-base-dao', 'set-extension', [Cl.principal(admin), Cl.bool(true)], admin));
  ok(call('set-min-deposit', [u(10)], admin));
  ok(call('update-par', [], admin));
  const par = read('get-par-scaled').value as bigint;

  // 51 contract sellers at the cheapest pool: an honest seller still joins
  // at any price.
  for (let i = 0; i <= 50; i++) ok(seller(i, 'deposit', [u(49), u(10)]));
  ok(call('deposit', [u(0), u(1000)], alice));

  // the freeze: whoever is in the pools then is committed. A seller that
  // filled a pool to scare others off cannot leave just before the close.
  w.mineTo(w.num('closes-at') - 144n);
  for (let i = 0; i <= 50; i++) err(seller(i, 'withdraw', [u(10)]), 15031);
  err(seller(0, 'move', [u(48), u(10_000)]), 15031);

  // and what sits in the cheapest pool sells, at the clearing price
  const p49 = par * 5100n / 10000n, p0 = par;
  w.fundTo(510n * p49 / PS + 500n * p0 / PS);
  w.mineTo(w.num('closes-at'));
  const r = ok(call('clear'));
  // pool 49 (510 micro-MIA) and pool 0 both reached: everyone is paid par
  eq(r.value['price-scaled'].value, p0);
  for (let i = 0; i <= 50; i++) eq(w.position(sellerId(i)).mia, 0n);
  assert.ok(w.position(alice).mia < 1000n);
});

test('rounding dust nobody owns does not set the price', async function () {
  const w = await world();
  const { sim, admin, alice, bob, carol, call, read } = w;
  ok(sim.callPublicFn('mock-base-dao', 'set-extension', [Cl.principal(admin), Cl.bool(true)], admin));
  ok(call('set-min-deposit', [u(10)], admin));
  ok(call('update-par', [], admin));
  const price = (t: number) => read('pool-price', [u(t)]).value as bigint;

  // a partial fill of pool 5, then both sellers leave: their shares round down
  // and one micro-MIA nobody owns is left. It leaves the pool with the last
  // seller, whose transaction moves only their own MIA; the next clear burns it
  ok(call('deposit', [u(5), u(1001)], alice));
  ok(call('deposit', [u(5), u(1000)], bob));
  w.fundTo(1000n * price(5) / PS);
  w.mineTo(w.num('closes-at'));
  ok(call('clear'));
  ok(call('withdraw', [u(w.position(alice)!.mia)], alice));
  const last = sim.callPublicFn('ccd015-redemption-book-mia-stx', 'withdraw', [u(w.position(bob)!.mia)], bob);
  assert.deepEqual(last.events.filter((e: any) => e.event.startsWith('ft_')).map((e: any) => e.event), ['ft_transfer_event']);
  assert.deepEqual([w.position(alice), w.position(bob), w.pool(5).mia], [null, null, 0n]);
  assert.deepEqual([w.num('unowned-mia'), w.mia(w.book)], [1n, 1n]);

  // more STX than MIA: carol alone, in pool 49, is paid pool 49's price
  ok(call('deposit', [u(49), u(10000)], carol));
  w.fundTo(20000n * price(0) / PS);
  w.mineTo(w.num('closes-at'));
  const burned = () => (sim.callReadOnlyFn('mock-mia', 'get-burned', [], admin).result as any).value as bigint;
  const burned0 = burned(), total0 = w.num('total-burned-mia');
  const r = ok(call('clear'));
  eq(r.value['price-scaled'].value, price(49));
  eq(r.value.acquired.value, 10000n);
  // the clear burned the leftover too, counted apart from the MIA it bought
  assert.deepEqual([w.num('unowned-mia'), w.num('total-unowned-burned'), w.mia(w.book)], [0n, 1n, 0n]);
  eq(burned() - burned0, w.num('total-burned-mia') - total0 + 1n);

  // the pool stays empty for a clear that reaches past it
  ok(call('deposit', [u(0), u(1000)], carol));
  w.mineTo(w.num('closes-at'));
  eq(ok(call('clear')).value.acquired.value, 1000n);
  eq(w.pool(5).mia, 0n);
});

test('rounding crumbs of STX go back to the budget when the last seller leaves a pool', async function () {
  const w = await world();
  const { sim, admin, alice, bob, call } = w;
  ok(sim.callPublicFn('mock-base-dao', 'set-extension', [Cl.principal(admin), Cl.bool(true)], admin));
  ok(call('set-min-deposit', [u(10)], admin));
  ok(call('update-par', [], admin));
  ok(call('deposit', [u(5), u(1001)], alice));
  ok(call('deposit', [u(5), u(1000)], bob));
  w.fundTo(1000n * (w.pool(5).price as bigint) / PS);
  w.mineTo(w.num('closes-at'));
  ok(call('clear'));
  ok(call('withdraw', [u(w.position(alice)!.mia)], alice));
  assert.ok(w.num('owed-ustx') > w.position(bob)!.ustx, 'a crumb is left while bob is in');
  const budget = w.num('budget-ustx'), crumb = w.num('owed-ustx') - w.position(bob)!.ustx;
  ok(call('withdraw', [u(w.position(bob)!.mia)], bob));
  eq(w.num('owed-ustx'), 0n);
  eq(w.num('budget-ustx'), budget + crumb);
});

test('weeks of fills that leave 1 micro-MIA do not cost the next seller their STX', async function () {
  const w = await world();
  const { sim, admin, alice, bob, call, read } = w;
  ok(sim.callPublicFn('mock-base-dao', 'set-extension', [Cl.principal(admin), Cl.bool(true)], admin));
  ok(call('set-min-deposit', [u(10_000_000_000)], admin));
  // mint MIA until par is about mainnet's (204,249): the rounding only shows at a real price
  const treasury = read('get-treasury-balance').value as bigint;
  const supply = read('get-mia-total-supply').value as bigint;
  const [from, to] = ['wallet_5', 'wallet_6'].map((name) => w.accounts.get(name)!);
  ok(sim.callPublicFn('mock-mia', 'transfer', [u(treasury * PS / 204_249n - supply), Cl.principal(from), Cl.principal(to), Cl.none()], from));
  ok(call('update-par', [], admin));
  const price = w.pool(0).price as bigint, budget = 3_000_000_000n;
  assert.ok(price > 204_000n && price < 205_000n);
  for (let week = 0; week < 5; week++) {
    w.fundTo(budget);
    const cap = (w.num('budget-ustx') as bigint) * PS / price; // what the clear buys in pool 0
    ok(call('deposit', [u(0), u(cap + 1n - w.pool(0).mia)], alice));
    w.mineTo(w.num('closes-at'));
    ok(call('clear'));
    eq(w.pool(0).mia, 1n);
    ok(call('claim', [], alice));
  }
  const amount = 1_000_000_000_000n; // 1M MIA
  ok(call('deposit', [u(0), u(amount)], bob));
  w.fundTo(budget);
  w.mineTo(w.num('closes-at'));
  ok(call('clear'));
  eq(w.position(bob)!.mia, 0n);
  const before = w.stx(bob), fair = amount * price / PS;
  ok(call('claim', [], bob));
  const paid = w.stx(bob) - before;
  assert.ok(paid <= fair && fair - paid < 10n, `paid ${paid} of ${fair}`);
});

test('a developer moves their half to a new address: the current one proposes, the new one confirms', async function () {
  const w = await world();
  const { sim, admin, alice, bob, dave } = w;
  const [rapha, friedger] = ['SP3PG1594FP1PS252REV00W2SB08VQ0PTZRJ872SG', 'SP3ESHH5K4RDSN7Z0CE1X4S674FT85HZW7DAR1HT0'];
  const devPay = `${admin}.ccd015-dev-pay-mia`;
  const dp = (fn: string, args: any[], who: string) => sim.callPublicFn('ccd015-dev-pay-mia', fn, args, who);
  const info = () => (sim.callReadOnlyFn('ccd015-dev-pay-mia', 'get-info', [], admin).result as any).value;

  // only a developer can propose, and only the proposed address can confirm
  err(dp('propose-rapha', [Cl.principal(dave)], dave), 15035);
  err(dp('propose-friedger', [Cl.principal(dave)], dave), 15035);
  // neither developer can propose for the other
  err(dp('propose-rapha', [Cl.principal(friedger)], friedger), 15035);
  err(dp('propose-friedger', [Cl.principal(rapha)], rapha), 15035);
  err(dp('confirm-rapha', [], alice), 15036);
  err(dp('confirm-friedger', [], alice), 15036);
  ok(dp('propose-rapha', [Cl.principal(alice)], rapha));
  eq(info()['next-rapha'].value.value, alice);
  err(dp('confirm-rapha', [], bob), 15036);
  err(dp('confirm-friedger', [], alice), 15036); // proposed for rapha's half only
  // proposing again replaces the proposal; proposing itself cancels it
  ok(dp('propose-rapha', [Cl.principal(bob)], rapha));
  err(dp('confirm-rapha', [], alice), 15036);
  ok(dp('propose-rapha', [Cl.principal(rapha)], rapha));
  eq(info()['next-rapha'].type, 'none');
  err(dp('confirm-rapha', [], bob), 15036);

  // rapha moves to alice; friedger is untouched and cannot move rapha's half
  ok(dp('propose-rapha', [Cl.principal(alice)], rapha));
  ok(dp('confirm-rapha', [], alice));
  eq(info().rapha.value, alice);
  eq(info().friedger.value, friedger);
  eq(info()['next-rapha'].type, 'none');
  err(dp('propose-rapha', [Cl.principal(bob)], rapha), 15035); // the old address has no say any more
  err(dp('confirm-rapha', [], alice), 15036); // a confirm is used once

  // both halves on one address: each can still be moved on its own
  ok(dp('propose-friedger', [Cl.principal(alice)], friedger));
  ok(dp('confirm-friedger', [], alice));
  eq(info().friedger.value, alice);
  ok(dp('propose-friedger', [Cl.principal(friedger)], alice));
  ok(dp('confirm-friedger', [], friedger));
  eq(info().rapha.value, alice);
  eq(info().friedger.value, friedger);

  // friedger cancels a change the same way
  ok(dp('propose-friedger', [Cl.principal(alice)], friedger));
  eq(info()['next-friedger'].value.value, alice);
  ok(dp('propose-friedger', [Cl.principal(friedger)], friedger));
  eq(info()['next-friedger'].type, 'none');
  err(dp('confirm-friedger', [], alice), 15036);

  // friedger moves too
  ok(dp('propose-friedger', [Cl.principal(bob)], friedger));
  ok(dp('confirm-friedger', [], bob));
  eq(info().friedger.value, bob);

  // the payout follows the new addresses
  ok(sim.callPublicFn('mock-mia', 'transfer', [u(10), Cl.principal(dave), Cl.principal(devPay), Cl.none()], dave));
  w.mineTo(info()['vests-at'].value);
  const [a0, b0, r0] = [w.mia(alice), w.mia(bob), w.mia(rapha)];
  ok(dp('pay-devs', [], dave));
  eq(w.mia(alice) - a0, 5n);
  eq(w.mia(bob) - b0, 5n);
  eq(w.mia(rapha), r0);
});

// The draft post-quantum SIP (github.com/stacksgov/sips/pull/287) gives accounts
// a new address, so whatever is paid to a fixed address must be able to move.
// Mainnet addresses from its test vectors: version 23 (SQ, individual, ML-DSA-65)
// and version 24 (SR, multisig, 2-of-3).
test('a developer can move their half to a post-quantum address of the draft SIP, and on to the next one', async function () {
  const w = await world();
  const { sim, admin, dave } = w;
  const [rapha, friedger] = ['SP3PG1594FP1PS252REV00W2SB08VQ0PTZRJ872SG', 'SP3ESHH5K4RDSN7Z0CE1X4S674FT85HZW7DAR1HT0'];
  const single = 'SQ18FJXVR1SANRV9CSNVQJHHGZHS0Y8JRWQWFGBQR', multisig = 'SR3PMN3X330CD46375Z1ZV4DGQ0ZNMFKBNWBRQPNM';
  const rotated = 'SQ2SHDMEFMNSXB1E811M2NWT41CGNGQRNQ2M4F3N2'; // another key: another address
  const dp = (fn: string, args: any[], who: string) => sim.callPublicFn('ccd015-dev-pay-mia', fn, args, who);
  const info = () => (sim.callReadOnlyFn('ccd015-dev-pay-mia', 'get-info', [], admin).result as any).value;

  // proposed while the new address cannot send yet: the current one stays in charge
  ok(dp('propose-rapha', [Cl.principal(single)], rapha));
  ok(dp('propose-friedger', [Cl.principal(multisig)], friedger));
  eq(info().rapha.value, rapha);
  eq(info()['next-rapha'].value.value, single);
  err(dp('confirm-rapha', [], multisig), 15036);
  ok(dp('confirm-rapha', [], single));
  ok(dp('confirm-friedger', [], multisig));
  err(dp('propose-rapha', [Cl.principal(rapha)], rapha), 15035); // the old ECDSA key has no say any more
  err(dp('propose-friedger', [Cl.principal(friedger)], friedger), 15035);

  // rotating a key gives a new address in the draft: the post-quantum account moves its half again
  ok(dp('propose-rapha', [Cl.principal(rotated)], single));
  ok(dp('confirm-rapha', [], rotated));
  eq(info().rapha.value, rotated);
  eq(info().friedger.value, multisig);

  ok(sim.callPublicFn('mock-mia', 'transfer', [u(10), Cl.principal(dave), Cl.principal(`${admin}.ccd015-dev-pay-mia`), Cl.none()], dave));
  w.mineTo(info()['vests-at'].value);
  ok(dp('pay-devs', [], dave));
  eq(w.mia(rotated), 5n);
  eq(w.mia(multisig), 5n);
  eq(w.mia(single), 0n);
});
