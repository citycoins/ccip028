import { test } from 'vitest';
import { fileURLToPath } from 'node:url';
import { dirname, resolve } from 'node:path';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import assert from 'node:assert/strict';
import { initSimnet } from '@stacks/clarinet-sdk';
import { Cl, cvToString } from '@stacks/transactions';

const testDir = dirname(fileURLToPath(import.meta.url));
const bookManifest = resolve(testDir, '../.build/harness/Clarinet.toml');

test('ccd015 redemption book against the source-pinned Clarinet manifest', async function () {
  const sim = await initSimnet(bookManifest, true, { trackCoverage: true, trackCosts: process.env.TEST_COSTS === '1' });
  const accounts = sim.getAccounts();
  const admin = accounts.get('deployer');
  const alice = accounts.get('wallet_1');
  const bob = accounts.get('wallet_2');
  const carol = accounts.get('wallet_3');
  const B = 'ccd015-redemption-book-mia-stx';
  const u = Cl.uint;
  const extension = Cl.contractPrincipal(admin, 'mock-book-extension');
  const cp = name => Cl.contractPrincipal(admin, name);
  const call = (fn, args = [], sender = alice) => sim.callPublicFn(B, fn, args, sender);
  const gov = (fn, args = []) => sim.callPublicFn('mock-book-extension', fn, args, admin);
  const maker = index => `mock-book-seller-${index}`;
  const read = (fn, args = []) => sim.callReadOnlyFn(B, fn, args, admin).result;
  const readContract = (contract, fn, args = []) => sim.callReadOnlyFn(contract, fn, args, admin).result;
  const ok = result => {
    assert.equal(result.result.type, 'ok', cvToString(result.result));
    return result.result.value;
  };
  const err = (result, code) => assert.equal(cvToString(result.result), `(err u${code})`);
  const eq = (actual, expected) => assert.equal(actual, expected);
  const parFor = amount => read('get-par-ustx', [u(amount)]).value;

  // Arrange the production book's exact DAO-extension identity and initial par.
  err(call('is-dao-or-extension', [], alice), 15000);
  ok(call('callback', [Cl.principal(alice), Cl.buffer(new Uint8Array())]));
  err(call('set-paused', [Cl.bool(true)]), 15000);
  err(call('set-min-deposit', [u(1)]), 15000);
  err(call('update-par', [], alice), 15000);
  ok(sim.callPublicFn('mock-base-dao', 'set-extension', [extension, Cl.bool(true)], admin));
  ok(gov('set-paused', [Cl.bool(false)]));
  err(gov('set-min-deposit', [u(0)]), 15001);
  ok(gov('set-min-deposit', [u(10)]));
  err(call('place-offer', [u(100), u(1)]), 15011);
  err(call('cross-book', [], alice), 15010);
  ok(sim.transferSTX(1n, `${admin}.${B}`, admin));
  err(call('cross-book', [], alice), 15011);
  ok(gov('update-par'));
  sim.mineEmptyBurnBlocks(432);

  // Read-only API and offer validation paths.
  assert.ok(cvToString(read('get-info')).includes('(paused false)'));
  assert.ok(read('get-par-scaled').value > 0n);
  assert.ok(read('get-par-ustx-per-1m-mia').value > 0n);
  assert.ok(read('get-treasury-balance').value > 0n);
  assert.ok(read('get-mia-total-supply').value > 0n);
  assert.equal(read('calculate-par').type, 'some');
  eq(read('get-offer-count').value, 0n);
  eq(cvToString(read('get-offer-book')), '(list )');
  assert.ok(cvToString(read('get-book-totals')).includes('(amount u0)'));
  eq(cvToString(read('get-offer', [Cl.principal(alice)])), 'none');
  assert.equal(read('at-or-below-par?', [u(1000), u(1)]).type, 'true');
  assert.equal(read('at-or-below-par?', [u(1000), u(parFor(1000) + 1n)]).type, 'false');
  eq(read('get-par-ustx', [u(0)]).value, 0n);
  // The 10 seated rungs (and only they) get the 10k MIA rung minimum.
  const rung = 'mia-rung-1000-v1';
  eq(cvToString(read('is-rung', [cp(rung)])), 'true');
  eq(cvToString(read('is-rung', [Cl.principal(alice)])), 'false');
  eq(read('min-deposit-for', [cp(rung)]).value, 10_000_000_000n);
  eq(read('min-deposit-for', [Cl.principal(alice)]).value, 10n);
  err(call('place-offer', [u(9), u(1)]), 15005);
  err(call('place-offer', [u(10_000_000_000_001n), u(1)]), 15001);
  err(call('place-offer', [u(100), u(0)]), 15001);
  err(call('place-offer', [u(100), u(1_000_000_000_000_001n)]), 15001);
  err(call('place-offer', [u(1000), u(parFor(1000) + 1n)]), 15008);

  // Sorted insertion, duplicate protection, updates with and without deposits.
  ok(call('place-offer', [u(1000), u(1)], alice));
  const oldPar = parFor(1000);
  ok(call('place-offer', [u(1000), u(oldPar * 3n / 4n)], bob));
  ok(call('place-offer', [u(1000), u(oldPar / 4n)], carol));
  eq(read('get-offer-count').value, 3n);
  const bookText = cvToString(read('get-offer-book'));
  assert.ok(bookText.indexOf(alice) < bookText.indexOf(carol));
  assert.ok(bookText.indexOf(carol) < bookText.indexOf(bob));
  assert.ok(cvToString(read('get-offer', [Cl.principal(bob)])).includes('(amount u1000)'));
  assert.ok(cvToString(read('get-book-totals')).includes('(amount u3000)'));
  err(call('place-offer', [u(1000), u(1)], alice), 15004);
  err(call('change-offer', [Cl.none(), u(1)], admin), 15002);
  err(call('cancel-offer', [], admin), 15002);
  ok(call('change-offer', [Cl.none(), u(oldPar / 2n)], alice));
  ok(call('change-offer', [Cl.some(u(50)), u(oldPar / 3n)], bob));
  ok(gov('set-min-deposit', [u(2000)]));
  ok(call('change-offer', [Cl.none(), u(1)], alice));
  err(call('change-offer', [Cl.some(u(1)), u(1)], alice), 15005);
  ok(gov('set-min-deposit', [u(10)]));
  err(call('change-offer', [Cl.none(), u(0)], bob), 15001);
  err(call('change-offer', [Cl.none(), u(1_000_000_000_000_001n)], bob), 15001);
  err(call('change-offer', [Cl.some(u(10_000_000_000_000n)), u(1)], bob), 15001);
  err(call('change-offer', [Cl.none(), u(parFor(1000) + 1n)], alice), 15008);
  ok(gov('set-paused', [Cl.bool(true)]));
  err(call('place-offer', [u(100), u(1)]), 15007);
  err(call('change-offer', [Cl.none(), u(1)]), 15007);
  err(call('cross-book', [], alice), 15007);
  ok(gov('set-paused', [Cl.bool(false)]));
  ok(call('cancel-offer', [], alice));

  // Refreshing par leaves stale high offers untouched; crossing skips them.
  ok(gov('update-par'));
  const currentPar = parFor(1000);
  ok(call('change-offer', [Cl.none(), u(currentPar / 2n)], carol));
  const carolAsk = currentPar / 2n;
  ok(sim.transferSTX(carolAsk + 1n, `${admin}.${B}`, admin));
  // A placed or changed regular offer fills only 2 burn blocks later.
  eq(cvToString(read('fillable?', [Cl.principal(carol)])), 'false');
  err(call('cross-book', [], bob), 15006);
  sim.mineEmptyBurnBlocks(1);
  eq(cvToString(read('fillable?', [Cl.principal(carol)])), 'false');
  sim.mineEmptyBurnBlocks(1);
  eq(cvToString(read('fillable?', [Cl.principal(carol)])), 'true');
  const beforeBurn = readContract('mock-mia', 'get-total-supply');
  const crossed = ok(call('cross-book', [], bob));
  // A 2-burn-block cooldown separates crosses.
  err(call('cross-book', [], alice), 15013);
  sim.mineEmptyBurnBlocks(1);
  err(call('cross-book', [], alice), 15013);
  sim.mineEmptyBurnBlocks(1);
  assert.ok(cvToString(crossed).includes('acquired'));
  // the first MIA bought (up to the test-scale 2,000 uMIA dev cap) is kept for the developers, not burned
  assert.ok(readContract('mock-mia', 'get-total-supply').value.value <= beforeBurn.value.value);
  assert.ok(cvToString(read('get-offer', [Cl.principal(bob)])).includes('(amount u1050)'));

  // A one-unit budget cannot buy one unit at the current ask; the partial fill
  // path then pays from a smaller-than-ask budget and leaves the remainder.
  ok(call('change-offer', [Cl.none(), u(parFor(1050))], bob));
  sim.mineEmptyBurnBlocks(2);
  ok(sim.transferSTX(1n, `${admin}.${B}`, admin));
  err(call('cross-book', [], alice), 15006);
  const partialBudget = parFor(1000) / 2n;
  ok(sim.transferSTX(partialBudget, `${admin}.${B}`, admin));
  const bobBefore = readContract('mock-mia', 'get-balance', [Cl.principal(bob)]).value.value;
  const partial = ok(call('cross-book', [], alice));
  // a partial fill leaving under 10k MIA is refunded to the seller, not kept
  eq(cvToString(read('get-offer', [Cl.principal(bob)])), 'none');
  assert.ok(cvToString(partial).includes('acquired'));
  assert.ok(readContract('mock-mia', 'get-balance', [Cl.principal(bob)]).value.value > bobBefore);
  // a partial fill leaving 10k MIA or more stays in the book
  const big = 30_000_000_000n;
  ok(call('place-offer', [u(big), u(parFor(big))], bob));
  sim.mineEmptyBurnBlocks(2);
  ok(sim.transferSTX(parFor(big) / 2n, `${admin}.${B}`, admin));
  ok(call('cross-book', [], alice));
  const kept = read('get-offer', [Cl.principal(bob)]);
  assert.ok(cvToString(kept).includes('(amount u'));
  assert.ok(kept.value.value.amount.value >= 10_000_000_000n);
  ok(call('cancel-offer', [], bob));
  sim.mineEmptyBurnBlocks(2);
  // bob re-places at par: the worst offer the full-book section below evicts
  ok(call('place-offer', [u(1050), u(parFor(1050))], bob));
  // a rung cheaper than bob reduces its offer and stays seated ahead of bob
  // (reduce-offer, bounty mxo4ye11 F), then leaves
  const rung5 = 'mia-rung-500-v1';
  ok(sim.callPublicFn(rung5, 'initialize', [u(500)], carol));
  ok(sim.callPublicFn(rung5, 'deposit', [u(10_000_000_000n)], carol));
  ok(sim.callPublicFn(rung5, 'withdraw', [u(4_000_000_000n)], carol));
  assert.ok(cvToString(read('get-offer', [cp(rung5)])).includes('(amount u6000000000)'));
  ok(sim.callPublicFn(rung5, 'withdraw', [u(10_000_000_000n)], carol));
  eq(cvToString(read('get-offer', [cp(rung5)])), 'none');

  // Fill the 40 regular slots, reject an equal-or-worse newcomer, then
  // admit a strictly cheaper offer and refund the evicted owner's MIA.
  for (let index = 0; index < 39; index += 1) {
    ok(sim.callPublicFn(maker(index), 'place', [u(1000), u(1)], admin));
  }
  eq(read('get-offer-count').value, 40n);
  ok(sim.callPublicFn(maker(39), 'place', [u(2000), u(1)], admin));
  eq(cvToString(read('get-offer', [Cl.principal(bob)])), 'none');
  // bounty mxjgk5iw (mxjk3qo3): the evictor cannot undo the eviction inside
  // the age window, neither by cancelling nor by raising its price per MIA
  eq(cvToString(read('evictor-locked?', [cp(maker(39))])), 'true');
  eq(cvToString(read('evictor-locked?', [cp(maker(0))])), 'false');
  err(sim.callPublicFn(maker(39), 'cancel', [], admin), 15015);
  err(sim.callPublicFn(maker(39), 'change', [u(2)], admin), 15015);
  ok(sim.callPublicFn(maker(39), 'change', [u(1)], admin));
  sim.mineEmptyBurnBlocks(2);
  // fillable now, but still locked for one more cross slot (4 blocks in all)
  eq(cvToString(read('evictor-locked?', [cp(maker(39))])), 'true');
  err(sim.callPublicFn(maker(39), 'cancel', [], admin), 15015);
  sim.mineEmptyBurnBlocks(2);
  eq(cvToString(read('evictor-locked?', [cp(maker(39))])), 'false');
  err(sim.callPublicFn(maker(40), 'place', [u(1000), u(2)], admin), 15003);
  eq(read('get-offer-count').value, 40n);

  // A seated rung still enters the full book (10 slots are reserved for rungs),
  // at its own 10k MIA minimum, and is never the offer a regular one evicts.
  ok(sim.callPublicFn(rung, 'initialize', [u(1000)], carol));
  ok(sim.callPublicFn(rung, 'deposit', [u(10_000_000_000n)], carol));
  assert.ok(cvToString(read('get-offer', [cp(rung)])).includes('(amount u10000000000)'));
  eq(read('get-offer-count').value, 41n);
  // a member withdraw takes only its share off the rung's offer: the rest stays seated
  // even under the 10k minimum (reduce-offer, bounty mxo4ye11 F), then tops back up
  ok(sim.callPublicFn(rung, 'withdraw', [u(5_000_000_000n)], carol));
  assert.ok(cvToString(read('get-offer', [cp(rung)])).includes('(amount u5000000000)'));
  ok(sim.callPublicFn(rung, 'deposit', [u(5_000_000_000n)], carol));
  assert.ok(cvToString(read('get-offer', [cp(rung)])).includes('(amount u10000000000)'));
  eq(read('get-offer-count').value, 41n);
  err(sim.callPublicFn(maker(40), 'place', [u(1000), u(1)], admin), 15003);
  ok(sim.callPublicFn(maker(40), 'place', [u(3000), u(1)], admin));
  assert.ok(cvToString(read('get-offer', [cp(rung)])).includes('(amount u10000000000)'));
  eq(read('get-offer-count').value, 41n);
  ok(sim.callPublicFn(maker(0), 'cancel', [], admin));
  eq(read('get-offer-count').value, 40n);

  // Recall all unspent STX without touching sellers' MIA or offer records.
  // This also covers the new public function in this suite's coverage gate.
  err(call('dao-recall-stx', [], alice), 15000);
  ok(sim.callPublicFn('mock-base-dao', 'set-extension', [Cl.principal(admin), Cl.bool(true)], admin));
  const recallBook = read('get-offer-book');
  const rewards = `${admin}.mock-treasury`;
  const rewardsBefore = sim.getAssetsMap().get('STX').get(rewards) ?? 0n;
  ok(sim.transferSTX(12345n, `${admin}.${B}`, admin));
  const recallBalance = sim.getAssetsMap().get('STX').get(`${admin}.${B}`);
  const recalled = ok(call('dao-recall-stx', [], admin));
  eq(recalled.value.payload.value.amount.value, recallBalance);
  eq(recalled.value.payload.value.to.value, rewards);
  eq(sim.getAssetsMap().get('STX').get(rewards), rewardsBefore + recallBalance);
  eq(sim.getAssetsMap().get('STX').get(`${admin}.${B}`) ?? 0n, 0n);
  assert.deepEqual(read('get-offer-book'), recallBook);
  err(call('dao-recall-stx', [], admin), 15010);
  // The recall left the mining backing untouched, so the zero-backing case below still holds.

  // Exercise the empty-backing and zero-snapshot guards without changing the
  // production formula or its dependencies.
  const wallet8 = accounts.get('wallet_8');
  const faucet = accounts.get('faucet');
  ok(sim.transferSTX(99_999_999_999_999n, admin, wallet8));
  ok(sim.transferSTX(99_999_999_999_999n, admin, faucet));
  ok(sim.transferSTX(1n, admin, wallet8));
  ok(sim.transferSTX(1n, admin, faucet));
  eq(read('get-treasury-balance').value, 0n);
  eq(read('calculate-par').type, 'none');
  err(gov('update-par'), 15012);
  ok(sim.transferSTX(1n, wallet8, admin));
  eq(read('calculate-par').value.value, 0n);
  err(gov('update-par'), 15012);

  // Fuel lock (Friedger, 3 days between fueling and crossing): only an extension
  // (the vault) reports a fuel; a fuel inside an open lock joins it and restarts the
  // clock only if it is bigger than what is already locked (mxo4ye11 A: dust lock).
  err(call('note-fuel', [u(5)], alice), 15000);
  // reduce-offer is for rungs only (bounty mxo4ye11 F)
  err(call('reduce-offer', [u(1), u(1)], alice), 15000);
  ok(call('note-fuel', [u(5)], admin));
  eq(cvToString(read('get-locked-fuel')), 'u5');
  assert.ok(read('get-fuel-unlocks-at').value > 0n);
  sim.mineEmptyBurnBlocks(100);
  ok(call('note-fuel', [u(2)], admin));
  eq(cvToString(read('get-locked-fuel')), 'u7');
  sim.mineEmptyBurnBlocks(332);
  eq(cvToString(read('get-locked-fuel')), 'u0');
  // dust opens a lock, a real fuel joins 1 block before it ends: the real fuel restarts it
  ok(call('note-fuel', [u(1)], admin));
  sim.mineEmptyBurnBlocks(431);
  ok(call('note-fuel', [u(1000)], admin));
  sim.mineEmptyBurnBlocks(1);
  eq(cvToString(read('get-locked-fuel')), 'u1001');
  sim.mineEmptyBurnBlocks(430);
  eq(cvToString(read('get-locked-fuel')), 'u1001');
  // dust joining the big lock does not push it back
  ok(call('note-fuel', [u(1)], admin));
  sim.mineEmptyBurnBlocks(1);
  eq(cvToString(read('get-locked-fuel')), 'u0');
  // developer pay (test scale): nothing before the vest block, then all held MIA,
  // half each; nothing left to pay right after
  err(call('pay-devs', [], alice), 15016);
  sim.mineEmptyBurnBlocks(2000);
  ok(call('pay-devs', [], alice));
  err(call('pay-devs', [], alice), 15016);
  // unpausing restarts the 3-day notice on the last fuel (bounty mxo4ye11 H)
  ok(gov('set-paused', [Cl.bool(true)]));
  ok(gov('set-paused', [Cl.bool(false)]));
  eq(cvToString(read('get-locked-fuel')), 'u1002');
  sim.mineEmptyBurnBlocks(432);
  eq(cvToString(read('get-locked-fuel')), 'u0');

  const sourcePath = resolve(testDir, '../../contracts/extensions/ccd015-redemption-book-mia-stx.clar');
  const source = readFileSync(sourcePath, 'utf8');
  const sourceSha256 = createHash('sha256').update(source).digest('hex');
  const report = sim.collectReport(false, '');
  const record = report.coverage.split('end_of_record').find(entry =>
    entry.includes('/ccd015-redemption-book-mia-stx.clar'));
  assert.ok(record, 'book coverage record is present');
  const functions = new Map([...record.matchAll(/^FNDA:(\d+),(.+)$/gm)].map(match => [match[2], Number(match[1])]));
  const publicNames = [...source.matchAll(/^\(define-(?:public|read-only)\s+\(([a-zA-Z0-9!?-]+)/gm)]
    .map(match => match[1]);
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
  assert.equal(branchHits, branchTotal, 'every book branch has a hit');
  assert.equal(functionHits, functionTotal, 'every instrumented book function has a hit');
  const results = resolve(testDir, '../.build/reports');
  mkdirSync(results, { recursive: true });
  writeFileSync(resolve(results, 'book.lcov'), lcov);
  writeFileSync(resolve(results, 'book.json'), JSON.stringify({
    sourceSha256, status: 'passed',
    publicFunctions: publicNames.length, publicFunctionsHit: publicNames.length,
    lineHits, lineTotal, branchHits, branchTotal, functionHits, functionTotal,
    uncoveredBranches: [...lcov.matchAll(/^BRDA:(\d+),\d+,\d+,(?:0|-)$/gm)].map(match => Number(match[1])),
  }, null, 2) + '\n');
});
test('mw4761 partly filled offers below 100k MIA can reprice but cannot add below the minimum', async function () {
  // Arrange: default minimum is 100k whole MIA, with six token decimals.
  const sim = await initSimnet(bookManifest, true, { trackCosts: process.env.TEST_COSTS === '1' });
  const accounts = sim.getAccounts();
  const dao = accounts.get('deployer')!;
  const seller = accounts.get('wallet_1')!;
  const book = 'ccd015-redemption-book-mia-stx';
  const bookPrincipal = `${dao}.${book}`;
  const minimum = 100_000n * 1_000_000n;
  function call(fn: string, args: any[] = [], sender = seller) {
    return sim.callPublicFn(book, fn, args, sender);
  }
  function read(fn: string, args: any[] = []) {
    return sim.callReadOnlyFn(book, fn, args, seller).result as any;
  }
  function ok(receipt: any) {
    assert.equal(receipt.result.type, 'ok', cvToString(receipt.result));
    return receipt.result.value;
  }
  function mia(who: string) {
    return (sim.callReadOnlyFn('mock-mia', 'get-balance', [Cl.principal(who)], seller).result as any).value.value;
  }
  function stx(who: string) { return sim.getAssetsMap().get('STX')?.get(who) ?? 0n; }
  ok(sim.callPublicFn('mock-base-dao', 'set-extension', [Cl.principal(dao), Cl.bool(true)], dao));
  ok(call('update-par', [], dao));
  assert.deepEqual(read('get-info').value['min-deposit'], Cl.uint(minimum));
  ok(call('place-offer', [Cl.uint(minimum), Cl.uint(1_000_000)]));
  ok(sim.transferSTX(500_000n, bookPrincipal, dao));
  sim.mineEmptyBurnBlocks(1008);
  ok(call('cross-book'));
  const leftover = minimum / 2n;
  const offer = read('get-offer', [Cl.principal(seller)]).value;
  assert.deepEqual(offer.value.amount, Cl.uint(leftover));
  assert.deepEqual(offer.value.ustx, Cl.uint(500_000));
  const sellerMia = mia(seller), bookMia = mia(bookPrincipal), sellerStx = stx(seller);

  // Act: reprice the actual remainder without adding a token or creating a slot.
  ok(call('change-offer', [Cl.none(), Cl.uint(400_000)]));

  // Assert: repricing works below the minimum and does not transfer funds.
  const repriced = read('get-offer', [Cl.principal(seller)]).value;
  assert.deepEqual(repriced.value.amount, Cl.uint(leftover));
  assert.deepEqual(repriced.value.ustx, Cl.uint(400_000));
  assert.deepEqual(read('get-offer-count'), Cl.uint(1));
  assert.equal(mia(seller), sellerMia);
  assert.equal(mia(bookPrincipal), bookMia);
  assert.equal(stx(seller), sellerStx);
  // Positive additions still obey the minimum, even when they raise an existing offer.
  assert.equal(cvToString(call('change-offer', [Cl.some(Cl.uint(1_000_000)), Cl.uint(300_000)]).result), '(err u15005)');
  assert.deepEqual(read('get-offer', [Cl.principal(seller)]).value, repriced);
  assert.equal(mia(seller), sellerMia);
  assert.equal(mia(bookPrincipal), bookMia);
  ok(call('cancel-offer'));
  assert.equal(mia(seller), sellerMia + leftover);
  assert.equal(mia(bookPrincipal), bookMia - leftover);
  assert.equal(stx(seller), sellerStx);
  assert.deepEqual(read('get-offer', [Cl.principal(seller)]), Cl.none());
  assert.deepEqual(read('get-offer-count'), Cl.uint(0));
});
