// stxer-ccd015-pool-costs.mjs: execution cost of the pool book at its worst
// case on a mainnet fork, after CCIP-028 activates (three real approver
// signals), with real MIA.
//
//   1. Fifty fresh sellers, funded with real MIA, deposit 20,000 MIA each,
//      one per pool (0-49): every pool is non-empty.
//   2. Epoch 1: the budget buys pools 49-1 outright and half of pool 0, at
//      par. A stranger clears (50 pools filled, one partly), then pays all
//      fifty sellers with one claim-many.
//   3. Epoch 2: sellers 1-49 deposit 10,000 MIA again into their pools;
//      seller 0 still has 10,000 MIA in pool 0. The budget buys everything:
//      the clear sells out all fifty pools, and claim-many pays them.
//   4. Epoch 3: a clear with every pool empty.
// Each cost is the node's execution_cost for the transaction, checked
// against the epoch 4.x tenure limits (/v2/pox block_limit). The cost of
// clear depends on the number of pools filled, not on the number of sellers.
// Unsigned simulated senders; nothing is broadcast.
// Run from the repo root: node simulations/stxer-ccd015-pool-costs.mjs
import { getAddressFromPrivateKey } from '@stacks/transactions';
import { harness, Cl, DEP, BOOK, DEV_PAY, MIA, CALLER, SELLER, STX_HOLDER, STX_SEND } from './_ccip028-fork.mjs';
import { readBook, poolPrice, PAR_SCALE } from '../bots/_chain.mjs';

const h = harness(process.env.SIM_RESULTS_DIR || 'simulations/results/ccd015-pool-costs');
const M = (n) => BigInt(n) * 1000000n;
const u = Cl.uint, P = Cl.principal;
const key = (i) => (i + 0x40).toString(16).padStart(2, '0').repeat(32) + '01';
const SELLERS = Array.from({ length: 50 }, (_, i) => getAddressFromPrivateKey(key(i), 'mainnet'));
// epoch 4.x tenure limits (/v2/pox epochs[].block_limit)
const LIMIT = { runtime: 5_000_000_000, read_count: 30_000, read_length: 200_000_000, write_count: 15_000, write_length: 15_000_000 };
const costs = (h.report.costs = []);

function cost(label, receipt) {
  const c = receipt.receipt.execution_cost;
  const share = Object.fromEntries(Object.keys(LIMIT).map((k) => [k, c[k] / LIMIT[k]]));
  const [dim, top] = Object.entries(share).sort((a, b) => b[1] - a[1])[0];
  costs.push({ label, ...c, binding: dim, percent: +(100 * top).toFixed(3) });
  console.log(`COST ${label}: ${JSON.stringify(c)} -> ${(100 * top).toFixed(3)}% of ${dim}`);
  h.save();
  return { ...c, percent: 100 * top };
}
const send = (label, amount, to) => h.call(label, STX_HOLDER, `${DEP}.${STX_SEND[0]}`, 'send', [u(amount), P(to)]);

async function main() {
  await h.setup({ offset: 50, extra: [STX_SEND] });
  const reader = h.reader();
  h.report.fixtures.push(`Fifty fresh sellers funded with real MIA by ${SELLER}; ${STX_HOLDER} sends the book its budget directly.`);
  const par = (await readBook(reader, BOOK)).par;
  h.check('pool 0 asks par', poolPrice(par, 0).toString(), par.toString());

  // ---- 1. one seller in every pool ----
  const Q1 = M(20000), Q2 = M(10000);
  for (const [i, who] of SELLERS.entries())
    await h.call(`fund seller ${i} with 20,000 MIA`, SELLER, MIA, 'transfer', [u(Q1), P(SELLER), P(who), Cl.none()], '(ok true)');
  let first;
  for (const [i, who] of SELLERS.entries()) {
    const r = await h.call(`seller ${i} deposits 20,000 MIA into pool ${i}`, who, BOOK, 'deposit', [u(i), u(Q1)]);
    if (!first) first = cost('deposit (new position)', r);
  }
  const b1 = await readBook(reader, BOOK);
  h.check('all 50 pools are non-empty', b1.pools.filter((q) => q > 0n).length, 50);

  // ---- 2. epoch 1: pools 49-1 sell out, pool 0 half ----
  const budget1 = ((49n * Q1 + Q1 / 2n) * par) / PAR_SCALE;
  await send(`real holder sends the book ${budget1} uSTX`, budget1, BOOK);
  await h.toClose('epoch 1');
  await h.read('preview: clearing pool 0', BOOK, '(get clearing-pool (preview-clear))', '(some u0)');
  const c1 = cost('clear: 49 pools sell out, pool 0 partly', await h.call('a stranger clears epoch 1', CALLER, BOOK, 'clear'));
  await h.read('pool 0 is half sold', BOOK, '(get mia (get-pool u0))', (v) => h.uint(v) >= Q1 / 2n && h.uint(v) <= Q1 / 2n + 1n);
  await h.read('pool 1 sold out', BOOK, '(get mia (get-pool u1))', 'u0');
  const m1 = cost('claim-many: 50 sellers', await h.call('a stranger claim-many for all fifty', CALLER, BOOK, 'claim-many', [Cl.list(SELLERS.map(P))]));

  // ---- 3. epoch 2: every pool sells out ----
  for (const [i, who] of SELLERS.entries()) {
    if (i === 0) continue;
    await h.call(`fund seller ${i} with 10,000 MIA`, SELLER, MIA, 'transfer', [u(Q2), P(SELLER), P(who), Cl.none()], '(ok true)');
    await h.call(`seller ${i} deposits 10,000 MIA into pool ${i} again`, who, BOOK, 'deposit', [u(i), u(Q2)]);
  }
  const b2 = await readBook(reader, BOOK);
  h.check('all 50 pools are non-empty again', b2.pools.filter((q) => q > 0n).length, 50);
  const total2 = b2.pools.reduce((x, q) => x + q, 0n);
  const budget2 = (total2 * par) / PAR_SCALE + 1000n;
  await send(`real holder sends the book ${budget2 - b2.budget} uSTX`, budget2 - b2.budget, BOOK);
  await h.toClose('epoch 2');
  const supply0 = h.uint(await h.read('MIA supply before', MIA, '(get-total-supply)'));
  const dev0 = h.uint(await h.read('developer-pay MIA before', MIA, `(get-balance '${DEV_PAY})`));
  const c2 = cost('clear: all 50 pools sell out', await h.call('a stranger clears epoch 2', CALLER, BOOK, 'clear'));
  h.check('the whole book goes to the developer-pay contract (under 20M MIA)', (h.uint(await h.read('developer-pay MIA after', MIA, `(get-balance '${DEV_PAY})`)) - dev0).toString(), total2.toString());
  h.check('nothing is burned: the real supply does not change', h.uint(await h.read('MIA supply after', MIA, '(get-total-supply)')).toString(), supply0.toString());
  const m2 = cost('claim-many: 50 sold-out sellers', await h.call('a stranger claim-many for all fifty again', CALLER, BOOK, 'claim-many', [Cl.list(SELLERS.map(P))]));
  await h.read('every position is gone', BOOK, `(get-position '${SELLERS[0]})`, 'none');

  // ---- 4. epoch 3: nothing to buy ----
  await h.toClose('epoch 3');
  const c3 = cost('clear: all pools empty', await h.call('a stranger clears an empty epoch 3', CALLER, BOOK, 'clear'));

  // ---- the budget ----
  for (const [label, c, max] of [['clear, 50 pools filled', c2, 1.5], ['clear, 49 + 1 partly', c1, 1.5], ['claim-many, 50', m1, 2], ['claim-many, 50 sold out', m2, 2], ['clear, empty', c3, 1], ['deposit', first, 0.2]])
    h.check(`${label}: under ${max}% of every tenure limit`, +c.percent.toFixed(3), (v) => v < max);
  h.check('a full clear costs more than an empty one', c2.read_count > c3.read_count, true);
  h.done();
}
main().catch(h.fail);
