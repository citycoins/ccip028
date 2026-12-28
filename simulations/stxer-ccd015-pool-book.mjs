// stxer-ccd015-pool-book.mjs: one week of the ccd015 pool book on a mainnet
// fork, after CCIP-028 activates (three real approver signals).
//
//   1. Four fresh sellers, funded with real MIA, deposit 300,000 MIA each into
//      pools 10, 20, 30 and 40; every refused call returns its exact error.
//      A move sends the MIA to the seller and back, so in deny mode it needs
//      the seller's MIA post-condition: a bait contract that moves a seller
//      to the cheapest pool is aborted, a move with the post-conditions works.
//   2. A real STX holder sends STX to the vault (standing in for sBTC
//      proceeds) and fuel-fair-book moves it to the book: at pool 20's price,
//      enough for pools 45, 40 and 30 and half of pool 20.
//   3. The freeze (the last day): withdrawals and moves to a dearer pool are
//      refused; a late seller still deposits 100,000 MIA into pool 45.
//   4. At the close a stranger clears. The book's result matches the local
//      clearing rule of bots/_chain.mjs: one price for everyone (pool 20),
//      pools 45, 40 and 30 sold out, pool 20 pro-rata, pool 10 untouched;
//      the MIA is kept for the developers (under their first 20M MIA), so
//      nothing is burned and the real supply does not change.
//   5. STX sent to the book after the clear is recalled by a DAO proposal to
//      the rewards treasury; the sellers' unclaimed STX stays (budget =
//      balance - owed) and the mining treasury does not change.
//   6. A stranger pays every seller with one claim-many.
//   7. Epoch 2 is open: the pool-20 seller withdraws its unsold MIA.
// Unsigned simulated senders; nothing is broadcast.
// Run from the repo root: node simulations/stxer-ccd015-pool-book.mjs
import { getAddressFromPrivateKey, Pc, PostConditionMode } from '@stacks/transactions';
import { harness, proposal, Cl, DEP, BOOK, DEV_PAY, VAULT, MIA, TREASURY, MINING_TREASURY, CALLER, SELLER, STX_HOLDER, STX_SEND, clearSplit } from './_ccip028-fork.mjs';
import { readBook, readPosition, clearLocal, poolPrice, PAR_SCALE } from '../bots/_chain.mjs';

const h = harness(process.env.SIM_RESULTS_DIR || 'simulations/results/ccd015-pool-book');
const M = (n) => BigInt(n) * 1000000n;
const fresh = (i) => getAddressFromPrivateKey(`b${i}`.repeat(32) + '01', 'mainnet');
const SELLERS = [[fresh(1), 10], [fresh(2), 20], [fresh(3), 30], [fresh(4), 40]];
const LATE = fresh(5), AMOUNT = M(300000), LATE_AMOUNT = M(100000);
const RECALL = 'test-pool-recall-stx';
// a contract the seller is lured into calling: it moves their position to the cheapest pool
const BAIT = ['sim-bait-move', '(define-public (claim-airdrop) (contract-call? .ccd015-redemption-book-mia-stx move u49))\n'];
const u = Cl.uint, P = Cl.principal;
const miaOf = (who) => `(unwrap-panic (contract-call? '${MIA} get-balance '${who}))`;

async function main() {
  await h.setup({ offset: 50, extra: [STX_SEND, BAIT, [RECALL, proposal(['(contract-call? .ccd015-redemption-book-mia-stx dao-recall-stx)'])]] });
  const reader = h.reader();
  h.report.fixtures.push(`Fresh sellers funded with real MIA by ${SELLER}; ${STX_HOLDER} sends STX to the vault for the book.`);
  const book0 = await readBook(reader, BOOK);
  h.check('epoch 1 is open, not frozen', `${book0.epoch} ${book0.frozen}`, '1 false');
  h.check('minimum deposit 10,000 MIA (set by CCIP-028)', book0.minDeposit.toString(), M(10000).toString());
  const par = book0.par;

  // ---- 1. deposits and refusals ----
  for (const [who] of [...SELLERS, [LATE]])
    await h.call(`fund ${who.slice(0, 8)} with MIA`, SELLER, MIA, 'transfer', [u(who === LATE ? LATE_AMOUNT : AMOUNT), P(SELLER), P(who), Cl.none()], '(ok true)');
  const [A] = SELLERS[0];
  await h.call('deposit into pool 50 -> (err u15030)', A, BOOK, 'deposit', [u(50), u(AMOUNT)], '(err u15030)');
  await h.call('deposit 0 -> (err u15001)', A, BOOK, 'deposit', [u(10), u(0)], '(err u15001)');
  await h.call('deposit under the minimum -> (err u15005)', A, BOOK, 'deposit', [u(10), u(M(9999))], '(err u15005)');
  await h.call('deposit over 10M MIA -> (err u15001)', A, BOOK, 'deposit', [u(10), u(M(10000001))], '(err u15001)');
  await h.call('deposit more MIA than held -> (err u1)', A, BOOK, 'deposit', [u(10), u(AMOUNT + 1n)], '(err u1)');
  for (const [who, pool] of SELLERS)
    await h.call(`${who.slice(0, 8)} deposits 300,000 MIA into pool ${pool}`, who, BOOK, 'deposit', [u(pool), u(AMOUNT)]);
  await h.call('a second deposit into another pool -> (err u15033)', A, BOOK, 'deposit', [u(11), u(M(10000))], '(err u15033)');
  await h.call('move to the same pool -> (err u15034)', A, BOOK, 'move', [u(10)], '(err u15034)');
  await h.call('withdraw without a position -> (err u15002)', CALLER, BOOK, 'withdraw', [u(1)], '(err u15002)');
  await h.call('claim without a position -> (err u15002)', CALLER, BOOK, 'claim', [], '(err u15002)');
  await h.call('claim-for without a position -> (err u15002)', A, BOOK, 'claim-for', [P(CALLER)], '(err u15002)');
  await h.call('clear before the close -> (err u15032)', CALLER, BOOK, 'clear', [], '(err u15032)');
  for (const [fn, args] of [['set-paused', [Cl.bool(true)]], ['set-min-deposit', [u(1)]], ['update-par', []], ['dao-recall-stx', []]])
    await h.call(`stranger ${fn} -> (err u15000)`, CALLER, BOOK, fn, args, '(err u15000)');
  // a move sends the MIA to the seller and back: in deny mode it needs the
  // seller's MIA post-condition, so a contract the seller calls cannot move it unseen
  const denyNone = { mode: PostConditionMode.Deny, pcs: [] };
  const moveOk = { mode: PostConditionMode.Deny, pcs: [Pc.principal(A).willSendEq(AMOUNT).ft(MIA, 'miamicoin'), Pc.principal(BOOK).willSendEq(AMOUNT).ft(MIA, 'miamicoin')] };
  await h.call('a bait contract moves the seller to pool 49, deny mode, no post-condition -> aborted', A, `${DEP}.${BAIT[0]}`, 'claim-airdrop', [], h.pcAborted, denyNone);
  await h.read('the position stays in pool 10', BOOK, `(get pool (unwrap-panic (get-position '${A})))`, 'u10');
  await h.call('a direct move without the post-condition, deny mode -> aborted', A, BOOK, 'move', [u(11)], h.pcAborted, denyNone);
  await h.call('the pool-10 seller moves to pool 11 and back (open window, deny mode, MIA out and back)', A, BOOK, 'move', [u(11)], h.ok, moveOk);
  await h.read('the seller keeps its MIA balance (0 outside the book)', MIA, `(get-balance '${A})`, '(ok u0)');
  await h.call('back to pool 10', A, BOOK, 'move', [u(10)], h.ok, moveOk);

  // ---- 2. the budget, through the vault ----
  const p20 = poolPrice(par, 20);
  const budget = (M(850000) * p20) / PAR_SCALE + 1n; // pools 45, 40, 30 and half of 20
  await h.call(`real holder sends ${budget} uSTX to the vault`, STX_HOLDER, `${DEP}.${STX_SEND[0]}`, 'send', [u(budget), P(VAULT)]);
  await h.call('permissionless fuel-fair-book', CALLER, VAULT, 'fuel-fair-book');
  h.check('the book can spend the fuel', (await readBook(reader, BOOK)).budget >= budget, true);

  // ---- 3. the freeze ----
  const closes = await h.toClose('freeze', 144n);
  await h.read('frozen a day before the close', BOOK, '(is-frozen)', 'true');
  await h.call('withdraw in the freeze -> (err u15031)', A, BOOK, 'withdraw', [u(1)], '(err u15031)');
  await h.call('move to a dearer pool in the freeze -> (err u15031)', A, BOOK, 'move', [u(9)], '(err u15031)');
  await h.call('the late seller deposits 100,000 MIA into pool 45 in the freeze', LATE, BOOK, 'deposit', [u(45), u(LATE_AMOUNT)]);

  // ---- 4. the clear ----
  await h.toClose('close');
  const before = await readBook(reader, BOOK);
  const want = clearLocal(before.pools, par, before.budget);
  h.report.predicted = { level: want.level, price: String(want.price), fills: want.fills.map(String) };
  h.check('local rule: the clear stops at pool 20', want.level, 20);
  await h.read('preview-clear agrees', BOOK, '(get clearing-pool (preview-clear))', '(some u20)');
  const supply0 = h.uint(await h.read('MIA supply before', MIA, '(get-total-supply)'));
  const mia0 = h.uint(await h.read('book MIA before', MIA, `(get-balance '${BOOK})`));
  const cleared = await h.call('a stranger clears epoch 1', CALLER, BOOK, 'clear');
  const acquired = want.fills.reduce((x, f) => x + f, 0n);
  h.check('the clear bought what the local rule says', h.uint(cleared.result.match(/acquired u\d+/)[0]).toString(), acquired.toString());
  const split = clearSplit(cleared);
  h.check('all of it goes to the developer-pay contract (under 20M MIA), none is burned', `${split.toDev} ${split.burned}`, `${acquired} 0`);
  h.check('the real supply does not change', h.uint(await h.read('MIA supply after', MIA, '(get-total-supply)')).toString(), supply0.toString());
  await h.read('total burned stays 0', BOOK, '(get total-burned-mia (get-info))', 'u0');
  await h.read('the book counts it as developer pay', BOOK, '(get total-to-dev-mia (get-info))', `u${acquired}`);
  await h.read('the developer-pay contract holds it', MIA, `(get-balance '${DEV_PAY})`, `(ok u${acquired})`);
  h.check('it left the book', h.uint(await h.read('book MIA after', MIA, `(get-balance '${BOOK})`)).toString(), (mia0 - acquired).toString());
  await h.call('pay-devs before the vesting block -> (err u15016)', CALLER, DEV_PAY, 'pay-devs', [], '(err u15016)');
  // a developer proposes a post-quantum address: a test vector of the draft SIP
  // (stacksgov/sips#287), version 23. Such an address cannot send a transaction
  // before the SIP's hard fork, so its confirm is only evaluated here;
  // tests/book/book.test.ts goes through the whole move.
  const FRIEDGER = 'SP3ESHH5K4RDSN7Z0CE1X4S674FT85HZW7DAR1HT0', PQ = 'SQ18FJXVR1SANRV9CSNVQJHHGZHS0Y8JRWQWFGBQR';
  await h.call('a developer proposes a post-quantum address', FRIEDGER, DEV_PAY, 'propose-friedger', [Cl.principal(PQ)]);
  await h.read('it waits for the new address', DEV_PAY, '(get next-friedger (get-info))', `(some ${PQ})`);
  await h.read('the current address stays until then', DEV_PAY, '(get friedger (get-info))', FRIEDGER);
  await h.read('confirm as the post-quantum address would succeed', DEV_PAY, '(is-ok (confirm-friedger))', 'true', PQ);
  await h.read('confirm as anyone else would not', DEV_PAY, '(is-ok (confirm-friedger))', 'false');
  await h.call('the real MIA token pays a post-quantum address', SELLER, MIA, 'transfer', [Cl.uint(5), Cl.principal(SELLER), Cl.principal(PQ), Cl.none()]);
  await h.read('it holds the MIA', MIA, `(get-balance '${PQ})`, '(ok u5)');
  const spent = want.fills.reduce((x, f, t) => x + (f * want.price) / PAR_SCALE, 0n);
  await h.read('owed = what the clear spent', BOOK, '(get owed-ustx (get-info))', `u${spent}`);
  await h.read('epoch 2 opens for a week', BOOK, '{ e: (get epoch (get-info)), c: (get closes-at (get-info)) }', `(tuple (c u${closes + 1008n}) (e u2))`);
  const expected = [...SELLERS, [LATE, 45]].map(([who, pool]) => {
    const q = pool === 45 ? LATE_AMOUNT : AMOUNT, f = (want.fills[pool] * q) / before.pools[pool];
    return { who, pool, sold: f, ustx: (f * want.price) / PAR_SCALE };
  });
  for (const e of expected) {
    const pos = await readPosition(reader, e.who, BOOK);
    const q = e.pool === 45 ? LATE_AMOUNT : AMOUNT;
    h.check(`pool ${e.pool}: unsold MIA (within 1 micro-MIA)`, (q - e.sold - pos.mia).toString(), (v) => BigInt(v) >= -1n && BigInt(v) <= 1n);
    h.check(`pool ${e.pool}: STX at pool 20's price (within 10 micro-STX, never more)`, (e.ustx - pos.ustx).toString(), (v) => BigInt(v) >= 0n && BigInt(v) <= 10n);
    e.pos = pos;
  }
  h.check('pool 10 is untouched', expected[0].pos.ustx.toString(), '0');
  h.check('pool 20 sold about half', expected[1].pos.mia > M(149000) && expected[1].pos.mia < M(151000), true);

  // ---- 5. recall keeps the sellers' STX ----
  const extra = M(100);
  await h.call('real holder sends 100 STX to the book after the clear', STX_HOLDER, `${DEP}.${STX_SEND[0]}`, 'send', [u(extra), P(BOOK)]);
  const b1 = await readBook(reader, BOOK);
  const r0 = await h.stx('rewards-v3 STX', TREASURY), m0 = await h.stx('mining-v3 STX', MINING_TREASURY);
  await h.signal3('recall proposal', `${DEP}.${RECALL}`);
  h.check('rewards-v3 up by exactly the budget', ((await h.stx('rewards-v3 STX after', TREASURY)) - r0).toString(), b1.budget.toString());
  h.check('mining-v3 unchanged', (await h.stx('mining-v3 STX after', MINING_TREASURY)).toString(), m0.toString());
  h.check('the book still holds what it owes', (await h.stx('book STX', BOOK)).toString(), b1.owed.toString());

  // ---- 6. one claim-many pays everyone ----
  const owners = expected.map((e) => e.who);
  const stx0 = await Promise.all(owners.map((w) => h.stx('seller STX', w)));
  const caller0 = await h.stx('stranger STX', CALLER);
  const total = expected.reduce((x, e) => x + e.pos.ustx, 0n);
  await h.call('a stranger claim-many for all five sellers', CALLER, BOOK, 'claim-many', [Cl.list(owners.map(P))], `(ok u${total})`);
  for (const [i, e] of expected.entries())
    h.check(`pool ${e.pool} seller paid its STX`, ((await h.stx('seller STX', e.who)) - stx0[i]).toString(), e.pos.ustx.toString());
  h.check('the stranger gets nothing', (await h.stx('stranger STX', CALLER)).toString(), caller0.toString());
  await h.read('owed is only rounding dust now', BOOK, '(get owed-ustx (get-info))', (v) => h.uint(v) <= 50n);

  // ---- 7. epoch 2: the unsold MIA can leave ----
  const [B] = SELLERS[1], left = expected[1].pos.mia;
  await h.call('pool-20 seller withdraws its unsold MIA', B, BOOK, 'withdraw', [u(left)]);
  await h.read('it holds that MIA again', BOOK, miaOf(B), `u${left}`);
  await h.read('its position is gone', BOOK, `(get-position '${B})`, 'none');
  h.done();
}
main().catch(h.fail);
