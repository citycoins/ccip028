import { test } from 'vitest';
import { fileURLToPath } from 'node:url';
import { dirname, resolve } from 'node:path';
import assert from 'node:assert/strict';
import { initSimnet } from '@stacks/clarinet-sdk';
import { Cl, cvToString } from '@stacks/transactions';
import { B, M, MIA, STX, err, ok, u, world } from '../lib/book-world.ts';

// Swarm sw_796r3y5q (entry by Elegant Jay). Which calls the book refuses at the
// exact limits, with which error, and that a refused call undoes everything, also
// the STX that it had already paid out or pulled from the vault: the weekly
// window, the freeze, the pause and its 288 blocks of notice, the minimum deposit,
// 10M MIA per deposit and the 50 pools. proofs/Ccd015/Refused.lean proves that
// such calls fail, but not which error they return. Runs on the build with the
// production dust limits (project `book-real`).

const manifest = process.env.BOOK_MANIFEST
  ?? resolve(dirname(fileURLToPath(import.meta.url)), '../.build/book-real/Clarinet.toml');
const MIN = 10_000n * MIA; // 10,000 MIA (ccip028 activation min-deposit)
const MAX_TX = 10n * M;    // 10,000,000 MIA (MAX_PER_TRANSACTION)

const mineTo = (w: Awaited<ReturnType<typeof world>>, height: bigint) => {
  const n = Number(height - BigInt(w.sim.burnBlockHeight));
  if (n > 0) w.sim.mineEmptyBurnBlocks(n);
};

test('clear window exact boundary (closes-at - 1 vs closes-at) and vault STX rollback on every refused clear', async () => {
  // Fresh uninitialized simnet to cover pre-update-par (ERR_PAR_NOT_SET) with STX waiting in the vault
  const sim = await initSimnet(manifest, true, { trackCoverage: false, trackCosts: false });
  const accounts = sim.getAccounts();
  const admin = accounts.get('deployer')!;
  const caller = accounts.get('wallet_1')!;
  const book = `${admin}.${B}`;
  const vault = `${admin}.ccd016-swap-vault-mia-v2`;
  const stxOf = (who: string) => sim.getAssetsMap().get('STX')?.get(who) ?? 0n;
  const info = () => (sim.callReadOnlyFn(B, 'get-info', [], admin).result as any).value;
  const call = (fn: string, args: any[] = [], sender = caller) => sim.callPublicFn(B, fn, args, sender);
  const gov = (fn: string, args: any[] = []) => ok(sim.callPublicFn('mock-book-extension', fn, args, admin));

  ok(sim.callPublicFn('mock-mia', 'transfer', [u(97_917_696_000n * MIA), Cl.principal(admin), Cl.principal(caller), Cl.none()], admin));
  ok(sim.callPublicFn('mock-base-dao', 'set-extension', [Cl.contractPrincipal(admin, 'mock-book-extension'), Cl.bool(true)], admin));
  gov('set-min-deposit', [u(MIN)]);

  // 5 STX waiting in the vault before par is set: clear runs fuel-fair-book first, then fails u15011 and must roll back
  const vaultSeed = 5n * STX;
  ok({ result: sim.transferSTX(vaultSeed, vault, admin).result });
  err(call('deposit', [u(10), u(MIN)]), 15011);
  err(call('clear'), 15011);
  assert.equal(stxOf(vault), vaultSeed, 'vault STX must stay in vault when clear fails u15011');
  assert.equal(info()['budget-ustx'].value, 0n);

  // Open epoch 1
  gov('update-par');
  const closesAt = info()['closes-at'].value as bigint;

  // Exact off-by-one: closes-at - 1 is still open -> clear MUST fail u15032 and roll back fuel-fair-book
  const deltaOpen = Number(closesAt - 1n - BigInt(sim.burnBlockHeight));
  if (deltaOpen > 0) sim.mineEmptyBurnBlocks(deltaOpen);
  assert.equal(BigInt(sim.burnBlockHeight), closesAt - 1n);
  err(call('clear'), 15032);
  assert.equal(stxOf(vault), vaultSeed, 'vault STX must stay in vault when clear fails u15032 at closes-at - 1');
  assert.equal(info()['budget-ustx'].value, 0n);

  // Pause at exact closes-at: window ended, but book is paused -> clear MUST fail u15007 and roll back fuel-fair-book
  sim.mineEmptyBurnBlocks(1);
  assert.equal(BigInt(sim.burnBlockHeight), closesAt);
  gov('set-paused', [Cl.bool(true)]);
  err(call('clear'), 15007);
  assert.equal(stxOf(vault), vaultSeed, 'vault STX must stay in vault when clear fails u15007 at closes-at');
  assert.equal(info()['budget-ustx'].value, 0n);

  // Unpausing at closes-at pushes closes-at out by UNPAUSE_NOTICE (288), so clear is u15032 until then
  gov('set-paused', [Cl.bool(false)]);
  const extendedClose = info()['closes-at'].value as bigint;
  assert.equal(extendedClose, closesAt + 288n);
  err(call('clear'), 15032);
  assert.equal(stxOf(vault), vaultSeed);

  // One block before the extended close: still u15032
  sim.mineEmptyBurnBlocks(287);
  assert.equal(BigInt(sim.burnBlockHeight), extendedClose - 1n);
  err(call('clear'), 15032);
  assert.equal(stxOf(vault), vaultSeed);

  // Exact extended close: clear succeeds and pulls the vault STX into the book
  sim.mineEmptyBurnBlocks(1);
  assert.equal(BigInt(sim.burnBlockHeight), extendedClose);
  ok(call('clear'));
  assert.equal(stxOf(vault), 0n);
  assert.equal(stxOf(book), vaultSeed);
  assert.equal(info().epoch.value, 2n);
});

test('freeze exact boundary (closes-at - 145 vs - 144), overdue window persistence, and move direction boundary', async () => {
  const w = await world();
  const [alice, bob] = w.wallets;
  const closesAt = w.v('closes-at');

  w.deposit(alice, 20, 3n * MIN);
  w.deposit(bob, 20, 3n * MIN);

  // Exact boundary - 1: closes-at - 145 is NOT frozen
  mineTo(w, closesAt - 145n);
  assert.equal(cvToString(w.sim.callReadOnlyFn(B, 'is-frozen', [], w.admin).result), 'false');
  ok(w.call('withdraw', [u(MIN)], alice));          // allowed before freeze
  ok(w.call('move', [u(19)], alice));                // dearer pool (19 < 20) allowed before freeze
  ok(w.call('move', [u(20)], alice));                // return to pool 20

  // Exact freeze start: closes-at - 144 IS frozen
  mineTo(w, closesAt - 144n);
  assert.equal(cvToString(w.sim.callReadOnlyFn(B, 'is-frozen', [], w.admin).result), 'true');
  err(w.call('withdraw', [u(1)], alice), 15031);     // even 1 micro-MIA refused
  err(w.call('move', [u(19)], alice), 15031);        // 1 step dearer (19 < 20) refused
  ok(w.call('deposit', [u(20), u(MIN)], alice));     // deposits stay open in freeze
  ok(w.call('move', [u(21)], alice));                // 1 step cheaper (21 > 20) allowed in freeze

  // Overdue window (at closes-at AND closes-at + 50, before clear is called): STILL frozen
  for (const h of [closesAt, closesAt + 50n]) {
    mineTo(w, h);
    assert.equal(cvToString(w.sim.callReadOnlyFn(B, 'is-frozen', [], w.admin).result), 'true');
    err(w.call('withdraw', [u(MIN)], alice), 15031);
    err(w.call('move', [u(20)], alice), 15031);      // dearer than 21
  }
  ok(w.call('move', [u(22)], alice));                // 1 step cheaper still allowed

  // While paused AND frozen: deposits and cheaper moves are blocked (u15007), withdrawals are allowed
  w.gov('set-paused', [Cl.bool(true)]);
  err(w.call('deposit', [u(22), u(MIN)], alice), 15007);
  err(w.call('deposit', [u(50), u(0)], alice), 15007); // pause guard runs before pool/amount guards
  err(w.call('move', [u(49)], alice), 15007);
  err(w.call('move', [u(50)], alice), 15007);          // pause guard runs before pool guard
  ok(w.call('withdraw', [u(3n * MIN)], alice));
  assert.equal(w.position(alice), null);
  w.gov('set-paused', [Cl.bool(false)]);
});

test('set-paused(false) exact UNPAUSE_NOTICE boundary (closes-at - 289, - 288, - 287)', async () => {
  const w = await world();
  const closesAt = w.v('closes-at');

  // At closes-at - 289: already > 288 blocks remaining -> closes-at unchanged
  mineTo(w, closesAt - 289n);
  w.gov('set-paused', [Cl.bool(true)]);
  w.gov('set-paused', [Cl.bool(false)]);
  assert.equal(w.v('closes-at'), closesAt);

  // At closes-at - 288: exactly 288 blocks remaining -> closes-at unchanged
  mineTo(w, closesAt - 288n);
  w.gov('set-paused', [Cl.bool(true)]);
  w.gov('set-paused', [Cl.bool(false)]);
  assert.equal(w.v('closes-at'), closesAt);

  // At closes-at - 287: 287 < 288 -> closes-at pushed forward to h + 288 (1 block later)
  mineTo(w, closesAt - 287n);
  w.gov('set-paused', [Cl.bool(true)]);
  w.gov('set-paused', [Cl.bool(false)]);
  assert.equal(w.v('closes-at'), closesAt + 1n);
  assert.equal(cvToString(w.sim.callReadOnlyFn(B, 'is-frozen', [], w.admin).result), 'false');
});

test('min-deposit (10,000 MIA), MAX_PER_TRANSACTION (10M MIA), and pool index exact boundaries', async () => {
  const w = await world();
  const [alice, bob] = w.wallets;

  // Deposit amount boundaries
  err(w.call('deposit', [u(0), u(0)], alice), 15001);
  err(w.call('deposit', [u(0), u(MIN - 1n)], alice), 15005); // 9,999.999999 MIA refused
  err(w.call('deposit', [u(50), u(MIN)], alice), 15030);     // pool 50 invalid
  err(w.call('deposit', [u(49), u(MAX_TX + 1n)], alice), 15001); // 10M + 1 uMIA refused

  // Exact min-deposit succeeds
  assert.equal(ok(w.call('deposit', [u(0), u(MIN)], alice)).value, MIN);
  err(w.call('move', [u(50)], alice), 15030);
  ok(w.call('move', [u(49)], alice));
  assert.equal(w.position(alice).pool, 49n);

  // Exact MAX_PER_TRANSACTION succeeds, and a second MAX_PER_TRANSACTION by the same seller succeeds (per-tx, not per-seller)
  assert.equal(ok(w.call('deposit', [u(49), u(MAX_TX)], bob)).value, MAX_TX);
  assert.equal(ok(w.call('deposit', [u(49), u(MAX_TX)], bob)).value, 2n * MAX_TX);

  // Withdraw exact boundaries: leaving min - 1 refused, leaving exact min succeeds, leaving 0 succeeds
  err(w.call('withdraw', [u(0)], bob), 15001);
  err(w.call('withdraw', [u(2n * MAX_TX + 1n)], bob), 15001);
  err(w.call('withdraw', [u(2n * MAX_TX - (MIN - 1n))], bob), 15005); // would leave 9,999.999999 MIA
  assert.equal(ok(w.call('withdraw', [u(2n * MAX_TX - MIN)], bob)).value, MIN); // leaves exact 10,000 MIA
  err(w.call('withdraw', [u(1)], bob), 15005); // leaving 9,999.999999 MIA refused
  assert.equal(ok(w.call('withdraw', [u(MIN)], bob)).value, 0n); // full exit always allowed
  assert.equal(w.position(bob), null);
});

test('every post-settle refusal rolls back STX payout, MIA balance, owed-ustx, pool and position state', async () => {
  const w = await world();
  const [alice, bob] = w.wallets;

  // Pool 49 (bob): sold out completely; Pool 20 (alice): partially filled, leaving > min-deposit unsold
  w.deposit(bob, 49, MIN);
  w.deposit(alice, 20, 4n * MIN);
  w.clear(w.cost(MIN, 49) + w.cost(MIN, 20)); // sells all of bob and ~part of alice

  const aRep = w.replay(alice)!;
  const bRep = w.replay(bob)!;
  assert.ok(aRep.ustx > 0n && aRep.mia > MIN, 'alice has unclaimed STX and > min unsold MIA');
  assert.ok(bRep.ustx > 0n && bRep.mia === 0n, 'bob is sold out with unclaimed STX');

  const snapshot = (who: string) => ({
    stx: w.stx(who),
    mia: w.mia(who),
    owed: w.v('owed-ustx'),
    pos: w.position(who),
    p20: w.pool(20),
    p49: w.pool(49),
  });
  const assertUnchanged = (who: string, run: () => any, code: number, label: string) => {
    const before = snapshot(who);
    err(run(), code);
    assert.deepEqual(snapshot(who), before, `${label}: refused call must roll back settle side effects`);
  };

  // Alice (partially filled, unclaimed STX > 0) — open epoch refusals
  assertUnchanged(alice, () => w.call('deposit', [u(21), u(MIN)], alice), 15033, 'deposit other pool');
  assertUnchanged(alice, () => w.call('withdraw', [u(aRep.mia - (MIN - 1n))], alice), 15005, 'withdraw below min');
  assertUnchanged(alice, () => w.call('withdraw', [u(aRep.mia + 1n)], alice), 15001, 'withdraw over balance');
  assertUnchanged(alice, () => w.call('move', [u(20)], alice), 15034, 'move same pool');

  // Bob (sold out, unclaimed STX > 0) — open epoch refusals
  assertUnchanged(bob, () => w.call('deposit', [u(49), u(MIN - 1n)], bob), 15005, 'sold-out deposit below min');
  assertUnchanged(bob, () => w.call('move', [u(48)], bob), 15002, 'sold-out move');
  assertUnchanged(bob, () => w.call('withdraw', [u(1)], bob), 15001, 'sold-out withdraw');

  // Enter freeze: Alice's withdraw and dearer move must roll back settle STX too
  mineTo(w, w.v('closes-at') - 144n);
  assertUnchanged(alice, () => w.call('withdraw', [u(MIN)], alice), 15031, 'withdraw during freeze');
  assertUnchanged(alice, () => w.call('move', [u(19)], alice), 15031, 'move dearer during freeze');

  // Both sellers still collect every uSTX earned once allowed
  assert.equal(w.claim(alice), aRep.ustx);
  assert.equal(w.claim(bob), bRep.ustx);
  w.check();
});

test('paused withdrawal during freeze still pays unclaimed STX and returns full MIA', async () => {
  const w = await world();
  const [alice] = w.wallets;
  w.deposit(alice, 30, 4n * MIN);
  w.clear(w.cost(MIN, 30));
  const due = w.replay(alice)!;
  assert.ok(due.ustx > 0n && due.mia > 0n);

  mineTo(w, w.v('closes-at') - 144n);
  assert.equal(cvToString(w.sim.callReadOnlyFn(B, 'is-frozen', [], w.admin).result), 'true');
  err(w.call('withdraw', [u(due.mia)], alice), 15031);

  w.gov('set-paused', [Cl.bool(true)]);
  const stxBefore = w.stx(alice);
  const miaBefore = w.mia(alice);
  assert.equal(ok(w.call('withdraw', [u(due.mia)], alice)).value, 0n);
  assert.equal(w.stx(alice) - stxBefore, due.ustx);
  assert.equal(w.mia(alice) - miaBefore, due.mia);
  assert.equal(w.position(alice), null);
  w.check();
});
