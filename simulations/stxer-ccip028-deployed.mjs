// The happy path for signalers: what happens after three signals, with the contracts
// that are DEPLOYED on mainnet. Nothing is deployed or patched on the fork.
//   1. three real approvers signal the deployed proposal, the third one runs it
//   2. three example sellers deposit 10M MIA each, at 60%, 75% and 90% of par
//   3. the sBTC rewards that really wait in the staking contract go to the treasury
//      and into the vault, which offers them on Jing; an example buyer takes them
//   4. a week later the book buys MIA with the STX, burns it (after the developer pay)
//      and pays the sellers
// Mainnet fork only: unsigned simulated senders, nothing is broadcast.
// Run (until the real activation): node simulations/stxer-ccip028-deployed.mjs
import { createHash } from 'node:crypto';
import { Cl, getAddressFromPrivateKey } from '@stacks/transactions';
import { SimulationBuilder } from 'stxer';
import { NODE, fetchJson, pinnedSource, sha256 } from './_env.mjs';
import { buyAsksAhead } from './_asks-ahead.mjs';
import { freshUpdate } from './_vault-live-v6-5.mjs';

process.env.DEPLOYER = 'SP28C2FPGX6QXP828163SCNH67965APA2GATSHM1A'; // before _ccip028-fork.mjs reads it
const F = await import('./_ccip028-fork.mjs');
const { APPROVERS, BASE, BOOK, CALLER, DEP, DIRECT, JING, MARKET, MIA, PROPOSAL, SBTC, SELLER: MIA_HOLDER, STX_HOLDER: BUYER, TREASURY, VAULT } = F;
const DEV_PAY = `${DEP}.${F.DEV_PAY_NAME}`;
const STAKING = 'SPN4Y5QPGQA8882ZXW90ADC2DHYXMSTN8VAR8C3X.ccd014-pox5-staking-mia';
const BURN_TO_EXIT = 'SP2PABAF9FTAJYNFZH93XENAJ8FVY99RRM50D2JG9.ccd013-burn-to-exit-mia';
const EARLIER = 'SP287ZSWRHF9NJEM0RE4SC5E9X6MVQCA8DTTQCC1P';
const DEPLOYED_AT = 9871847;
const FILES = [`contracts/extensions/${F.DEV_PAY_NAME}.clar`, `contracts/extensions/${F.VAULT_NAME}.clar`,
  `contracts/extensions/${F.BOOK_NAME}.clar`, `contracts/proposals/${F.PROPOSAL_NAME}.clar`];
const id = (file) => `${DEP}.${file.split('/').pop().replace('.clar', '')}`;
const M = 1000000n, AMOUNT = 10000000n * M;
// three new addresses, and the pool of each: pool n asks for (100 - n)% of par
const SELLERS = [[1, 40], [2, 25], [3, 10]].map(([i, pool]) => [getAddressFromPrivateKey(`c${i}`.repeat(32) + '01', 'mainnet'), pool]);

const h = F.harness('simulations/results/ccip028-deployed');
const u = Cl.uint, P = Cl.principal;
const has = (text) => function includes(v) { return v.includes(text); };
const field = (v, key) => BigInt(v.match(new RegExp(`\\(${key} u(\\d+)\\)`))[1]);

async function main() {
  // the deployed bytes are the repository's, and the CCIP's
  for (const f of FILES) {
    const [addr, name] = id(f).split('.');
    const { source } = await fetchJson(`/v2/contracts/source/${addr}/${name}?proof=0`);
    h.report.sourceHashes[id(f)] = sha256(source);
    h.check(`deployed ${name} = the pinned source`, sha256(source), sha256(pinnedSource(f)));
  }
  const tip = (await fetchJson('/extended/v2/blocks?limit=1')).results[0].height;
  const height = Number(process.env.SIM_BLOCK_HEIGHT || Math.max(DEPLOYED_AT + 1, tip - 5));
  h.report.parentHeight = height;
  h.sid = await SimulationBuilder.new({ stacksNodeAPI: NODE }).useBlockHeight(height).withSender(CALLER)
    .addEvalCode(BOOK, `(list ${FILES.map((f) => `(contract-hash? '${id(f)})`).join(' ')})`).run();
  h.report.simulationId = h.sid; h.report.url = `https://stxer.xyz/simulations/mainnet/${h.sid}`;
  console.log(h.report.url); h.save();
  await h.read('the fork runs the same code (SHA-512/256 of the four contracts)', BOOK,
    `(list ${FILES.map((f) => `(contract-hash? '${id(f)})`).join(' ')})`,
    `(list ${FILES.map((f) => `(ok 0x${createHash('sha512-256').update(pinnedSource(f)).digest('hex')})`).join(' ')})`);
  const start = await h.tip();

  // ---- 1. the signals ----
  const state = `{ vault-enabled: (contract-call? '${BASE} is-extension '${VAULT}), old-burn-to-exit-enabled: (contract-call? '${BASE} is-extension '${BURN_TO_EXIT}), proposal-ran: (is-some (contract-call? '${BASE} executed-at '${PROPOSAL})), book-open: (and (> (get par-scaled (get-info)) u0) (not (get paused (get-info)))), par-in-stx-per-1m-mia: (/ (get-par-ustx-per-1m-mia) u1000000) }`;
  const before = await h.read('before the signals', BOOK, state, has('(proposal-ran false)'));
  h.check('nothing is active yet', before.includes('(vault-enabled false)') && before.includes('(book-open false)'), true);
  let signals = h.uint(await h.read('signals so far', DIRECT, `(get-signals '${PROPOSAL})`));
  for (const who of APPROVERS) {
    if (signals === 3n) break;
    if (await h.read(`${who} has signalled?`, DIRECT, `(has-signalled '${PROPOSAL} '${who})`) === 'true') continue;
    signals += 1n;
    await h.call(`signal ${signals} of 3`, who, DIRECT, 'direct-execute', [P(PROPOSAL)], `(ok u${signals})`);
  }
  const after = await h.read('after the third signal', BOOK, state, has('(proposal-ran true)'));
  h.check('the vault is enabled, the book is open, the old burn-to-exit is off',
    after.includes('(vault-enabled true)') && after.includes('(book-open true)') && after.includes('(old-burn-to-exit-enabled false)'), true);
  const par = field(await h.read('the par price', BOOK, '{ par: (get-par-ustx-per-1m-mia) }'), 'par');
  await h.read('the earlier deployment is shut off', `${EARLIER}.${F.BOOK_NAME}`,
    `{ paused: (get paused (get-info)), vault-enabled: (contract-call? '${BASE} is-extension '${EARLIER}.${F.VAULT_NAME}) }`, '(tuple (paused true) (vault-enabled false))');

  // ---- 2. the sellers ----
  h.report.fixtures.push(`Example sellers: three new addresses, given 10M real MIA each by the holder ${MIA_HOLDER}.`);
  for (const [who, pool] of SELLERS) {
    await h.call(`example: ${who.slice(0, 6)} gets 10M MIA`, MIA_HOLDER, MIA, 'transfer', [u(AMOUNT), P(MIA_HOLDER), P(who), Cl.none()], '(ok true)');
    await h.call(`${who.slice(0, 6)} offers 10M MIA at ${100 - pool}% of par`, who, BOOK, 'deposit', [u(pool), u(AMOUNT)], `(ok u${AMOUNT})`);
  }

  // ---- 3. the rewards become STX (every call here can be made by anyone) ----
  const waiting = h.uint(await h.read('sBTC rewards that wait in the staking contract (real)', SBTC, `(get-balance '${STAKING})`));
  await h.call('forward-rewards: to the rewards treasury', CALLER, STAKING, 'forward-rewards', [], '(ok true)');
  const rewards = h.uint(await h.read('sBTC in the rewards treasury', SBTC, `(get-balance '${TREASURY})`, function atLeast(v) { return h.uint(v) >= waiting; }));
  await h.call('fund-from-treasury: into the vault', CALLER, VAULT, 'fund-from-treasury', [], has(`(amount u${rewards})`));
  const lazer = await freshUpdate(Number((await h.tip()).block_time));
  const ask = (lazer.mid * 10001n) / 10000n; // 1 bp over the oracle's mid
  const swap = (label, ustx) => h.call(label, BUYER, MARKET, 'swap', [u(ustx), u(ask), lazer.cv, P(SBTC), Cl.stringAscii('sbtc-token'),
    P('SM1793C4R5PZ4NS4VQ4WMP7SKKYVH8JZEWSZ9HCCR.token-stx-v-1-2'), Cl.stringAscii('wstx'), Cl.bool(false)]);
  let ahead = 0n; // STX for other asks at this price or under it, which are matched first
  await buyAsksAhead({ price: ask, mid: lazer.mid, read: (code) => h.read('other asks on Jing', MARKET, code), swap: async (ustx) => { ahead = ustx; } });
  await h.call('jing-place: the vault offers all of it on Jing at the oracle price + 0.01%', CALLER, VAULT, 'jing-place', [lazer.cv], has(`(amount u${rewards})`));
  if (await h.read('waits for the keeper of Jing?', MARKET, `(is-some (get-token-x-pending-deposit '${VAULT}))`) === 'true')
    await h.call('the keeper of Jing settles the offer', JING, MARKET, 'settle-token-x-deposit', [P(VAULT), lazer.cv, P(SBTC), Cl.stringAscii('sbtc-token')]);
  h.report.fixtures.push(`Example buyer: ${BUYER}, a real STX holder, takes the vault's whole offer. On mainnet the sale depends on the market.`);
  for (let n = 1, left = rewards; left > 0n; n++) {
    h.check(`purchase ${n}: at most 3 are needed`, n <= 3, true);
    await swap(`example: a buyer takes the vault's sBTC on Jing (${n})`, takeFor(ask, left) + (n === 1 ? ahead : 0n));
    left = field(await h.read('the vault', VAULT, '(get-status)'), 'jing-resting');
  }
  await h.call('fuel-fair-book: the STX goes to the book', CALLER, VAULT, 'fuel-fair-book');
  const budget = await h.stx('STX in the book', BOOK);

  // ---- 4. the weekly auction ----
  const closes = field(await h.read('the auction', BOOK, '{ closes-at: (get closes-at (get-info)), now: burn-block-height }'), 'closes-at');
  h.check('it closes 1008 Bitcoin blocks (a week) after the activation', Number(closes) - start.burn_height, function week(v) { return v >= 1008 && v <= 1010; });
  await h.advance('a week passes', Number(closes) - (await h.tip()).burn_height, 600);
  const preview = await h.read('what the clear will do', BOOK, '(preview-clear)', has('(clearing-pool (some u10))'));
  h.check('it buys all 30M MIA', `${field(preview, 'acquired')}`, `${3n * AMOUNT}`);
  const supply = h.uint(await h.read('MIA supply before', MIA, '(get-total-supply)'));
  const split = F.clearSplit(await h.call('clear: anyone starts the weekly purchase', CALLER, BOOK, 'clear'));
  h.check('20M MIA are developer pay, the rest is burned', `${split.toDev / M} ${split.burned / M}`, '20000000 10000000');
  h.check('the MIA supply falls by what was burned', `${supply - h.uint(await h.read('MIA supply after', MIA, '(get-total-supply)'))}`, `${split.burned}`);
  await h.read('the developer pay is locked until Bitcoin block 1,006,600 (~mid-June 2027)', DEV_PAY,
    `{ holds-mia: (/ (unwrap-panic (contract-call? '${MIA} get-balance '${DEV_PAY})) u1000000), now: burn-block-height }`, has('(holds-mia u20000000)'));
  const spent = (3n * AMOUNT * field(preview, 'price-scaled')) / 100000000n;
  for (const [who, pool] of SELLERS) {
    await h.call(`claim-for: ${who.slice(0, 6)} is paid`, CALLER, BOOK, 'claim-for', [P(who)]);
    const paid = await h.stx(`${who.slice(0, 6)} asked for ${100 - pool}% of par, has STX`, who);
    h.check('the same price for every seller: 90% of par (rounded down)', Number(spent / 3n - paid), function dust(v) { return v >= 0 && v <= 10; });
  }
  await h.read('the book afterwards', BOOK,
    '{ mia-bought: (/ (get total-bought-mia (get-info)) u1000000), mia-burned: (/ (get total-burned-mia (get-info)) u1000000), stx-paid: (/ (get total-spent-ustx (get-info)) u1000000), stx-for-the-next-weeks: (/ (get budget-ustx (get-info)) u1000000), epoch: (get epoch (get-info)) }', has('(epoch u2)'));
  const stx = (ustx) => Number(ustx) / 1e6;
  h.report.outcome = { parStxPer1mMia: stx(par), rewardsSbtc: Number(rewards) / 1e8, stxRaised: stx(budget), miaBought: 30000000, miaBurned: Number(split.burned / M),
    developerPayMia: Number(split.toDev / M), stxPaidToSellers: stx(spent), stxLeftForNextWeeks: stx(budget - spent) };
  console.log(JSON.stringify(h.report.outcome));
  h.done();
}

// the micro-STX a buyer sends to get exactly `sats` at `price` (the market keeps 20 bps)
function takeFor(price, sats) {
  const guess = (sats * price * 10020n) / 10000000000n / 10000n;
  for (let t = guess - 5000n; t < guess + 5000n; t++) if ((((t * 10000n) / 10020n) * 10000000000n) / price === sats) return t;
  throw new Error(`no amount buys exactly ${sats} sats at ${price}`);
}
main().catch(h.fail);
