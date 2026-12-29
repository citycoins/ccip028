// CCIP-028 on a mainnet fork: activation, one vault cycle (Jing maker window,
// router swap, fuel-fair-book), then the pool book's first weekly clear and
// a claim made for the seller by a stranger (claim-for). Also: activation shuts
// off the earlier deployment, whose proposal already has a live signal.
// Mainnet-fork only: unsigned simulated senders, never broadcasts transactions.
// Exact repository source bytes; no SetContractCode, governance bypass or var-set.
import fs from 'node:fs';
import { Cl, cvToString, deserializeCV } from '@stacks/transactions';
import { SimulationBuilder, getSimulationResult, getSimulationTip, submitSimulationSteps, callContract } from 'stxer';
import { ROUTER_V6, ROUTER_V6_ID, ROUTER_V6_SHA, routerV6Note } from './_router-v6.mjs';
import { NODE, PINS, sha256, fetchJson } from './_env.mjs';
import { clearSplit } from './_ccip028-fork.mjs';

// Jing's deployer: the market, the router and the market keeper
const JING = 'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22';
// the CCIP-028 deployer (dev pay, vault, book, proposal); DEPLOYER rehearses the real one
const DEP = process.env.DEPLOYER || JING;
const DAO = 'SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH';
const BASE = `${DAO}.base-dao`, DIRECT = `${DAO}.ccd001-direct-execute`;
const TREASURY = `${DAO}.ccd002-treasury-mia-rewards-v3`;
const SBTC = 'SM3VDXK3WZZSA84XXFKAFAF15NNZX32CTSG82JFQ4.sbtc-token';
const MIA = 'SP1H1733V5MZ3SZ9XRW9FKYGEZT0JDGEB8Y634C7R.miamicoin-token-v2';
const DIA = 'SP1G48FZ4Y7JY8G2Z0N51QTCYGBQ6F4J43J77BQC0.dia-oracle';
const MARKET = `${JING}.markets-sbtc-stx-jing-v6-5`;
const BOOK_NAME = 'ccd015-redemption-book-mia-stx', VAULT_NAME = 'ccd016-swap-vault-mia-v2', DEV_PAY_NAME = 'ccd015-dev-pay-mia';
const PROPOSAL_NAME = 'ccip028-activate-mia-fair-redemption';
const BOOK = `${DEP}.${BOOK_NAME}`, VAULT = `${DEP}.${VAULT_NAME}`, PROPOSAL = `${DEP}.${PROPOSAL_NAME}`, DEV_PAY = `${DEP}.${DEV_PAY_NAME}`;
// the earlier CCIP-028 deployment: same contract names, never to be activated
const EARLIER = 'SP287ZSWRHF9NJEM0RE4SC5E9X6MVQCA8DTTQCC1P';
const EARLIER_BOOK = `${EARLIER}.${BOOK_NAME}`, EARLIER_VAULT = `${EARLIER}.${VAULT_NAME}`, EARLIER_PROPOSAL = `${EARLIER}.${PROPOSAL_NAME}`;
const APPROVERS = ['SP7DGES13508FHRWS1FB0J3SZA326FP6QRMB6JDE', 'SP3YYGCGX1B62CYAH4QX7PQE63YXG7RDTXD8BQHJQ',
  'SPN4Y5QPGQA8882ZXW90ADC2DHYXMSTN8VAR8C3X', 'SP2R0DQYR7XHD161SH2GK49QRP1YSV7HE9JSG7W6G', 'SP372JVX6EWE2M0XPA84MWZYRRG2M6CAC4VVC12V1'];
const CALLER = 'SP102V8P0F7JX67ARQ77WEA3D3CFB5XW39REDT0AM';
const SBTC_HOLDER = 'SP2C7BCAP2NH3EYWCCVHJ6K0DMZBXDFKQ56KR7QN2';
const SELLER = 'SP3HXJJMJQ06GNAZ8XWDN1QM48JEDC6PP6W3YZPZJ';
const OUT = process.env.SIM_RESULTS_DIR || 'simulations/results/ccip028-activation';
fs.mkdirSync(OUT, { recursive: true });
const report = { status: 'running', checks: [], fixtures: [], sourceHashes: {}, receipts: [], updates: [] };
let sid;
function save() { fs.writeFileSync(`${OUT}/result.json`, JSON.stringify(report, null, 2) + '\n'); }
function check(label, actual, expected) {
  const pass = typeof expected === 'function' ? expected(actual) : actual === expected;
  report.checks.push({ label, actual, expected: typeof expected === 'function' ? expected.toString() : expected, pass });
  console.log(`${pass ? 'PASS' : 'FAIL'} ${label}: ${actual}`); save();
  if (!pass) throw new Error(`${label}: ${actual}`);
  return actual;
}
function decode(step) {
  const r = step?.Result ?? step;
  if (r?.Eval && 'Ok' in r.Eval) return cvToString(deserializeCV(r.Eval.Ok));
  if (r?.Transaction?.Ok && !r.Transaction.Ok.vm_error && !r.Transaction.Ok.post_condition_aborted)
    return cvToString(deserializeCV(r.Transaction.Ok.result));
  throw new Error(`Simulation engine: ${JSON.stringify(r)}`);
}
async function read(label, contract, code, expected) {
  const res = await submitSimulationSteps(sid, { steps: [{ Eval: [CALLER, '', contract, code] }] });
  report.receipts.push({ label, ...res });
  const value = decode(res.steps[0]);
  if (expected !== undefined) check(label, value, expected);
  else { console.log(`READ ${label}: ${value}`); save(); }
  return value;
}
function ok(value) { return value.startsWith('(ok'); }
function uint(value) { const match = value.match(/u(\d+)/); if (!match) throw new Error(`Not uint: ${value}`); return BigInt(match[1]); }
async function call(label, sender, contract, functionName, functionArgs = [], expected = ok) {
  const result = await callContract(sid, { sender, contract, functionName, functionArgs, fee: 0 });
  report.receipts.push({ label, sender, contract, functionName, ...result });
  check(label, result.vmError || (result.pcAborted ? 'post-condition-aborted' : result.result), expected);
  return result;
}
const json = fetchJson;
async function update(label) {
  // Public frontend access key; override with FAKTORY_API_KEY if rotated.
  const key = process.env.FAKTORY_API_KEY || 'jc_e4d2e10396eef95215a7afd492f42d743a3325739d29200c2a28b256f778be01';
  const { data } = await json('https://faktory-dao-backend.vercel.app/api/auction/pyth-lazer-update?pair=sbtc-stx', { headers: { 'x-api-key': key } });
  report.updates.push({ label, ...data }); save();
  return { cv: Cl.bufferFromHex(data.hex.replace(/^0x/, '')), x: BigInt(data.priceX), y: BigInt(data.priceY), timestamp: BigInt(data.timestampUs) / 1000n };
}
async function main() {
  const tip = (await json(`${NODE}/extended/v1/block?limit=1`)).results[0];
  // A recent parent leaves room for 289 synthetic one-second burn blocks
  // without requiring future signed oracle data. Height, not elapsed seconds,
  // controls this vault's patience window. No vault parameter is shortened.
  const height = Number(process.env.SIM_BLOCK_HEIGHT || tip.height - 600);
  const block = await json(`${NODE}/extended/v1/block/by_height/${height}`);
  report.parentBlock = block;
  report.fixtures.push('Unsigned simulated senders; no real approvals or asset transfers.',
    '289 synthetic burn blocks at one second each; tests the full 288-block window, not two days of market evolution.');
  const files = [`contracts/extensions/${DEV_PAY_NAME}.clar`, `contracts/extensions/${VAULT_NAME}.clar`, `contracts/extensions/${BOOK_NAME}.clar`, `contracts/proposals/${PROPOSAL_NAME}.clar`];
  let builder = SimulationBuilder.new({ stacksNodeAPI: NODE }).useBlockHeight(height).withSender(DEP);
  report.fixtures.push(routerV6Note(height));
  report.sourceHashes[`${ROUTER_V6_ID} (live)`] = ROUTER_V6_SHA;
  for (const [i, file] of files.entries()) {
    const source = fs.readFileSync(file, 'utf8');
    const hash = sha256(source); report.sourceHashes[file] = hash;
    check(`pinned ${file} (tests/source-hashes.json)`, hash, PINS[file]);
    if (i === 1) check(`vault binds ${ROUTER_V6}`, source.includes(`'${ROUTER_V6_ID})`), true);
    if (i === 3) check('proposal leeway is 10%', source.includes('set-leeway-bps u1000)'), true);
    builder = builder.addContractDeploy({ contract_name: [DEV_PAY_NAME, VAULT_NAME, BOOK_NAME, PROPOSAL_NAME][i], source_code: source });
  }
  sid = await builder.run(); report.simulationId = sid; report.url = `https://stxer.xyz/simulations/mainnet/${sid}`;
  console.log(report.url); save();
  const setup = await getSimulationResult(sid); report.setup = setup;
  let i = 0;
  for (const step of setup.steps) if (step.Result?.Transaction) check(`deploy ${files[i++]}`, decode(step), (v) => v === 'true' || v === '(ok true)');
  check('4 deploy receipts (dev pay + vault + book + proposal)', i, 4);
  report.initialTip = await getSimulationTip(sid);
  await read('Direct Execute enabled', BASE, `(is-extension '${DIRECT})`, 'true');
  await read('ccd013 enabled before activation', BASE, `(is-extension 'SP2PABAF9FTAJYNFZH93XENAJ8FVY99RRM50D2JG9.ccd013-burn-to-exit-mia)`, 'true');
  await read('live signal threshold', DIRECT, '(get-signals-required)', 'u3');
  for (const who of APPROVERS) await read(`real approver ${who}`, DIRECT, `(is-approver '${who})`, 'true');
  await read('sunset and current height', DIRECT, '{ sunset: (var-get sunsetBlock), height: block-height, open: (< block-height (var-get sunsetBlock)) }', function open(v) { return v.includes('(open true)'); });
  const earlierSignals = uint(await read('live signals of the earlier proposal: at least 1, under 3', DIRECT, `(get-signals '${EARLIER_PROPOSAL})`, function some(v) { return uint(v) >= 1n && uint(v) < 3n; }));
  await read('the earlier book has no par: its proposal could run', EARLIER_BOOK, '(get-par-scaled)', 'u0');
  for (const [index, who] of APPROVERS.slice(0, 3).entries()) {
    await call(`approver signal ${index + 1}`, who, DIRECT, 'direct-execute', [Cl.principal(PROPOSAL)], `(ok u${index + 1})`);
    await read(`vault enabled after signal ${index + 1}`, BASE, `(is-extension '${VAULT})`, index === 2 ? 'true' : 'false');
  }
  await read('ccd013 disabled by activation', BASE, `(is-extension 'SP2PABAF9FTAJYNFZH93XENAJ8FVY99RRM50D2JG9.ccd013-burn-to-exit-mia)`, 'false');
  await read('proposal execution recorded', BASE, `(executed-at '${PROPOSAL})`, function recorded(v) { return v.startsWith('(some u'); });
  const par = uint(await read('par micro-STX per 1M MIA', BOOK, '(get-par-ustx-per-1m-mia)'));
  report.parStxPerMillionMia = Number(par) / 1e6;
  check('par near 2042 STX per 1M MIA (within 2%)', Number(par) / 1e6, function near(v) { return Math.abs(v - 2042) / 2042 < 0.02; });
  await read('book unpaused', BOOK, '(get paused (get-info))', 'false');
  await read('book minimum deposit 10,000 MIA', BOOK, '(get min-deposit (get-info))', 'u10000000000');
  // the earlier deployment: par set (its proposal refuses that), book paused, vault off
  await read('the earlier book has the same par', EARLIER_BOOK, '(get-par-scaled)', await read('par-scaled at activation', BOOK, '(get-par-scaled)'));
  await read('the earlier book is paused', EARLIER_BOOK, '(get paused (get-info))', 'true');
  let signals = earlierSignals;
  for (const who of APPROVERS) {
    if (await read(`${who} has signalled the earlier proposal?`, DIRECT, `(has-signalled '${EARLIER_PROPOSAL} '${who})`) === 'true') continue;
    const last = signals === 2n;
    await call(`earlier proposal, signal ${signals + 1n}${last ? ': the threshold, and it cannot run' : ''}`, who, DIRECT, 'direct-execute', [Cl.principal(EARLIER_PROPOSAL)], last ? '(err u28001)' : `(ok u${signals + 1n})`);
    if (last) break;
    signals += 1n;
  }
  await read('the earlier proposal has not run', BASE, `(executed-at '${EARLIER_PROPOSAL})`, 'none');
  await read('the earlier vault is not an extension', BASE, `(is-extension '${EARLIER_VAULT})`, 'false');
  await read('treasury allows sBTC', TREASURY, `(is-allowed '${SBTC})`, 'true');
  await read('10% leeway active', VAULT, '(get leeway-bps (get-config))', 'u1000');
  await read('zero Pyth fee budget', VAULT, '(get pyth-fee-budget (get-config))', 'u0');
  await read('vault launch config', VAULT, '(get-config)');
  report.activationPassed = true; save();
  const treasurySats = uint(await read('treasury sBTC before funding', SBTC, `(get-balance '${TREASURY})`));
  if (treasurySats < 100000n) {
    const topup = 100000n - treasurySats;
    report.fixtures.push(`Real holder ${SBTC_HOLDER} transfers ${topup} sats into rewards treasury on the fork.`);
    await call('fund treasury from real sBTC holder', SBTC_HOLDER, SBTC, 'transfer', [Cl.uint(topup), Cl.principal(SBTC_HOLDER), Cl.principal(TREASURY), Cl.none()]);
  }
  await call('the earlier vault cannot take the treasury sBTC -> (err u2000)', CALLER, EARLIER_VAULT, 'fund-from-treasury', [], '(err u2000)');
  // pool book: the seller deposits into the cheapest pool (49, 51% of par),
  // so the vault's proceeds buy as much of it as they can at one price
  const miaAmount = 100000000000n, POOL = 49n;
  await read('seller owns at least 100000 MIA', MIA, `(>= (unwrap-panic (get-balance '${SELLER})) u${miaAmount})`, 'true');
  await call('seller deposits 100000 MIA into pool 49', SELLER, BOOK, 'deposit', [Cl.uint(POOL), Cl.uint(miaAmount)]);
  await read('the deposit sits in pool 49', BOOK, '(get mia (get-pool u49))', `u${miaAmount}`);
  await call('permissionless fund-from-treasury', CALLER, VAULT, 'fund-from-treasury');
  await read('maker window open', VAULT, '(window-open)', 'true');
  const u1 = await update('placement');
  await call('permissionless jing-place', CALLER, VAULT, 'jing-place', [u1.cv]);
  if (await read('pending deposit?', MARKET, `(is-some (get-token-x-pending-deposit '${VAULT}))`) === 'true')
    await call('keeper settles vault deposit', JING, MARKET, 'settle-token-x-deposit', [Cl.principal(VAULT), u1.cv, Cl.principal(SBTC), Cl.stringAscii('sbtc-token')]);
  await read('vault resting on real Jing market', VAULT, '(get jing-resting (get-status))', function positive(v) { return uint(v) > 0n; });
  const advanced = await submitSimulationSteps(sid, { steps: [{ AdvanceBlocks: { bitcoin_blocks: 289, stacks_blocks_per_bitcoin: 1, bitcoin_interval_secs: 1 } }] });
  report.receipts.push({ label: 'advance full maker window', ...advanced }); save();
  if (advanced.steps.some(function failed(step) { return step.Result?.AdvanceBlocks?.Err; })) throw new Error(JSON.stringify(advanced));
  report.elapsedTip = await getSimulationTip(sid);
  check('advanced 289 Bitcoin blocks', report.elapsedTip.burn_height - report.initialTip.burn_height, 289);
  await read('maker window elapsed', VAULT, '(window-elapsed)', 'true');
  const u2 = await update('liquidation');
  await call('permissionless jing-reclaim', CALLER, VAULT, 'jing-reclaim', [Cl.some(u2.cv)]);
  await call('permissionless router-swap', CALLER, VAULT, 'router-swap', [u2.cv]);
  const proceeds = uint(await read('vault STX proceeds', VAULT, `(stx-get-balance '${VAULT})`));
  check('the router sale raised STX', proceeds > 0n, true);
  await call('permissionless fuel-fair-book', CALLER, VAULT, 'fuel-fair-book');
  await read('all STX proceeds reached book', BOOK, `(stx-get-balance '${BOOK})`, `u${proceeds}`);
  // the first clear: CCIP-028's update-par opened epoch 1, closing 1008
  // Bitcoin blocks (a week) after activation
  const closes = uint(await read('epoch 1 closes at', BOOK, '(get closes-at (get-info))'));
  check('epoch 1 closes 1008 Bitcoin blocks after activation', (closes - BigInt(report.initialTip.burn_height)).toString(), function week(v) { return BigInt(v) >= 1008n && BigInt(v) <= 1010n; });
  await call('clear before the close -> (err u15032)', CALLER, BOOK, 'clear', [], '(err u15032)');
  const toFreeze = Number(closes - 144n - BigInt((await getSimulationTip(sid)).burn_height));
  const adv = await submitSimulationSteps(sid, { steps: [{ AdvanceBlocks: { bitcoin_blocks: toFreeze, stacks_blocks_per_bitcoin: 1, bitcoin_interval_secs: 1 } }] });
  report.receipts.push({ label: 'advance to the freeze', ...adv }); save();
  await read('the book is frozen a day before the close', BOOK, '(is-frozen)', 'true');
  await call('seller cannot withdraw in the freeze -> (err u15031)', SELLER, BOOK, 'withdraw', [Cl.uint(1n)], '(err u15031)');
  const adv2 = await submitSimulationSteps(sid, { steps: [{ AdvanceBlocks: { bitcoin_blocks: 144, stacks_blocks_per_bitcoin: 1, bitcoin_interval_secs: 1 } }] });
  report.receipts.push({ label: 'advance to the close', ...adv2 }); save();
  check('the fork is at the close', BigInt((await getSimulationTip(sid)).burn_height) >= closes, true);
  const preview = await read('preview-clear', BOOK, '(preview-clear)');
  const acquired = uint(preview.match(/acquired u\d+/)[0]);
  const priceScaled = uint(preview.match(/price-scaled u\d+/)[0]);
  const spend = (acquired * priceScaled) / 100000000n; // one pool filled: what fill-step pays
  const parScaled = uint(await read('par-scaled', BOOK, '(get-par-scaled)'));
  check('the clearing price is pool 49: 51% of par', priceScaled.toString(), ((parScaled * 5100n) / 10000n).toString());
  check('the clear buys from pool 49 only', preview.includes('(clearing-pool (some u49))'), true);
  check('it buys MIA (the proceeds are worth more than one micro-MIA)', acquired > 0n, true);
  const supplyBefore = uint(await read('MIA supply before the clear', MIA, '(get-total-supply)'));
  const bookMia = uint(await read('book MIA before the clear', MIA, `(get-balance '${BOOK})`));
  const cleared = await call('permissionless clear', CALLER, BOOK, 'clear');
  const supplyAfter = uint(await read('MIA supply after the clear', MIA, '(get-total-supply)'));
  const split = clearSplit(cleared);
  check('the acquired MIA goes to the developer-pay contract (under 20M MIA), none is burned', `${split.toDev} ${split.burned}`, `${acquired} 0`);
  check('the real token supply does not change', supplyAfter.toString(), supplyBefore.toString());
  await read('book burn accounting', BOOK, '(get total-burned-mia (get-info))', 'u0');
  await read('the book counts it as developer pay', BOOK, '(get total-to-dev-mia (get-info))', `u${acquired}`);
  await read('the developer-pay contract holds it', MIA, `(get-balance '${DEV_PAY})`, `(ok u${acquired})`);
  check('it left the book', uint(await read('book MIA after the clear', MIA, `(get-balance '${BOOK})`)).toString(), (bookMia - acquired).toString());
  await call('pay-devs before the vesting block -> (err u15016)', CALLER, DEV_PAY, 'pay-devs', [], '(err u15016)');
  await read('owed to sellers = the STX the clear spent', BOOK, '(get owed-ustx (get-info))', `u${spend}`);
  await read('epoch 2 opened', BOOK, '{ epoch: (get epoch (get-info)), closes-at: (get closes-at (get-info)) }', `(tuple (closes-at u${closes + 1008n}) (epoch u2))`);
  const sellerBefore = uint(await read('seller STX before claiming', BOOK, `(stx-get-balance '${SELLER})`));
  await call('a stranger claims for the seller (claim-for)', CALLER, BOOK, 'claim-for', [Cl.principal(SELLER)]);
  const sellerAfter = uint(await read('seller STX after the claim', BOOK, `(stx-get-balance '${SELLER})`));
  check('the seller is paid what the clear spent (at most a few micro-STX of rounding stay)', (spend - (sellerAfter - sellerBefore)).toString(), function dust(v) { return BigInt(v) >= 0n && BigInt(v) <= 10n; });
  // a sold-out position is deleted by the claim; otherwise the unsold MIA stays in pool 49
  await read('the position after the claim', BOOK, `(get-position '${SELLER})`,
    acquired === miaAmount ? 'none' : `(some (tuple (fills-left u0) (mia u${miaAmount - acquired}) (pool u49) (ustx u0)))`);
  report.priceCheck = { acquired: String(acquired), spend: String(spend), priceScaled: String(priceScaled) };
  await read('remaining vault state', VAULT, '(get-status)');
  report.status = 'passed'; save();
  console.log(`PASS ${report.checks.length}/${report.checks.length}: ${report.url}`);
}
main().catch(function failure(error) { report.status = 'failed'; report.error = error.stack || String(error); save(); console.error(error); process.exitCode = 1; });
