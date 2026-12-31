// Mainnet checks for the CCIP-028 deployment, read-only (nothing is signed or sent):
//   node deploy/check.mjs <DEPLOYER>
// The stage follows from the chain:
//   predeploy  the four contract names are free at DEPLOYER
//   deployed   dev pay, vault, book and proposal are deployed; the proposal has not executed
//   activated  base-dao has executed the proposal
// Every stage checks the local sources against tests/source-hashes.json, the
// live Jing market and router the vault binds (deployed bytes pinned), and the
// DAO: Direct Execute enabled, its threshold, approvers and sunset.
// Exit code 1 if any check fails. STACKS_API_URL overrides the node (default Hiro).
import { existsSync, readFileSync } from 'node:fs';
import { Cl, serializeCV, deserializeCV, cvToString } from '@stacks/transactions';
import { NODE, PINS, sha256, pinnedSource, fetchJson } from '../simulations/_env.mjs';

const DEPLOYER = process.argv[2] || process.env.DEPLOYER;
if (!/^S[PM][0-9A-Z]{38,40}$/.test(DEPLOYER || '')) {
  console.error('usage: node deploy/check.mjs <DEPLOYER>   (a mainnet SP/SM address)');
  process.exit(2);
}
const CCD = 'SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH';
const BASE = `${CCD}.base-dao`, DIRECT = `${CCD}.ccd001-direct-execute`, TREASURY = `${CCD}.ccd002-treasury-mia-rewards-v3`;
const SBTC = 'SM3VDXK3WZZSA84XXFKAFAF15NNZX32CTSG82JFQ4.sbtc-token';
const JING = 'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22';
// deployed bytes of the Jing contracts the vault binds (as in simulations/)
const LIVE = {
  [`${JING}.markets-sbtc-stx-jing-v6-5`]: '2e838afd3bac2e3de72f9e512912231c57c1c1f2120d41a6772ebbb4ed18b96f',
  [`${JING}.swap-router-sbtc-stx-jing-v6-1`]: '9a047f84ecede795beca93453b65474963ee25bb76d05b6d2ce69b13b8ebdb5c',
};
// the five approvers known at the time of writing; the count must reach the threshold
const APPROVERS = ['SP7DGES13508FHRWS1FB0J3SZA326FP6QRMB6JDE', 'SP3YYGCGX1B62CYAH4QX7PQE63YXG7RDTXD8BQHJQ',
  'SPN4Y5QPGQA8882ZXW90ADC2DHYXMSTN8VAR8C3X', 'SP2R0DQYR7XHD161SH2GK49QRP1YSV7HE9JSG7W6G', 'SP372JVX6EWE2M0XPA84MWZYRRG2M6CAC4VVC12V1'];
const FILES = Object.keys(PINS); // dev pay, vault, book, proposal (deploy order)
const name = (f) => f.split('/').pop().replace(/\.clar$/, '');
const [DEV_PAY, BOOK, VAULT, PROPOSAL] = ['ccd015-dev-pay-mia', 'ccd015-redemption-book-mia-stx', 'ccd016-swap-vault-mia-v2', 'ccip028-activate-mia-fair-redemption'].map((n) => `${DEPLOYER}.${n}`);
// what the proposal sets (contracts/proposals/ccip028-activate-mia-fair-redemption.clar)
const ACTIVATION = { 'window-blocks': 288n, 'leeway-bps': 1000n, 'slippage-bps': 100n, 'max-chunk-sats': 1000000n, 'maker-spread-bps': 1n,
  'dia-band-bps': 1000n, 'router-cooldown-blocks': 1n, 'no-pyth-slippage-bps': 1000n, 'pyth-fee-budget': 0n };
// the earlier CCIP-028 deployment, which activation shuts off
const EARLIER = 'SP287ZSWRHF9NJEM0RE4SC5E9X6MVQCA8DTTQCC1P';
const [EARLIER_BOOK, EARLIER_VAULT, EARLIER_PROPOSAL] = [BOOK, VAULT, PROPOSAL].map((id) => `${EARLIER}.${id.split('.')[1]}`);
// Nodes ask for 1 micro-STX per byte of the whole deploy transaction: the source, its name, and 121 bytes
// of header and signature. Clarinet's estimate leaves out most of these, so its fees can be too low.
const minFee = (f) => BigInt(Buffer.byteLength(pinnedSource(f)) + name(f).length + 121);
const PLAN = new URL('../deployments/default.mainnet-plan.yaml', import.meta.url);

// ---- helpers ----
let failed = 0;
const check = (label, ok, detail = '') => { if (!ok) failed++; console.log(`${ok ? 'ok  ' : 'FAIL'} ${label}${detail ? `: ${detail}` : ''}`); return ok; };
const info = (label, detail) => console.log(`..   ${label}: ${detail}`);
const val = (cv) => {
  switch (cv.type) {
    case 'int': case 'uint': return BigInt(cv.value);
    case 'true': return true; case 'false': return false;
    case 'none': return null; case 'some': return val(cv.value);
    case 'ok': return { ok: val(cv.value) }; case 'err': return { err: val(cv.value) };
    case 'tuple': return Object.fromEntries(Object.entries(cv.value).map(([k, v]) => [k, val(v)]));
    case 'list': return cv.value.map(val);
    default: return cv.value; // address, contract, ascii, utf8, buffer
  }
};
async function read(contract, fn, args = []) {
  const [addr, n] = contract.split('.');
  const r = await fetchJson(`/v2/contracts/call-read/${addr}/${n}/${fn}`, { method: 'POST', headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ sender: DEPLOYER, arguments: args.map((a) => `0x${serializeCV(a)}`) }) });
  if (!r.okay) throw new Error(`${contract}.${fn}: ${r.cause}`);
  const cv = deserializeCV(r.result);
  return { v: val(cv), s: cvToString(cv) };
}
async function dataVar(contract, v) {
  const [addr, n] = contract.split('.');
  const r = await fetchJson(`/v2/data_var/${addr}/${n}/${v}?proof=0`);
  return val(deserializeCV(r.data));
}
async function source(contract) { // null when not deployed
  const [addr, n] = contract.split('.');
  const r = await fetch(`${NODE}/v2/contracts/source/${addr}/${n}?proof=0`);
  if (r.status === 404) return null;
  if (!r.ok) throw new Error(`HTTP ${r.status} ${contract}`);
  return (await r.json()).source;
}

// ---- checks ----
console.log(`CCIP-028 deployment checks for deployer ${DEPLOYER} on ${NODE}\n`);
const chain = await fetchJson('/v2/info');
const EPOCH41 = 979500;
info('chain', `stacks tip ${chain.stacks_tip_height}, tenure ${chain.tenure_height}, burn ${chain.burn_block_height}, ${chain.server_version.split(' (')[0]}`);

console.log('\n# local sources');
for (const f of FILES) { try { pinnedSource(f); check(`${f} matches its pin`, true, PINS[f].slice(0, 12)); } catch (e) { check(`${f} matches its pin`, false, e.message); } }

console.log('\n# mainnet contracts the sources bind');
for (const [id, want] of Object.entries(LIVE)) { const s = await source(id); check(`${id} deployed bytes`, s && sha256(s) === want, s ? sha256(s).slice(0, 12) : 'not deployed'); }
for (const id of [BASE, DIRECT, TREASURY, SBTC, `${CCD}.ccd002-treasury-mia-mining-v3`, 'SPN4Y5QPGQA8882ZXW90ADC2DHYXMSTN8VAR8C3X.ccd014-pox5-staking-mia',
  'SP466FNC0P7JWTNM2R9T199QRZN1MYEDTAR0KP27.miamicoin-token', 'SP1H1733V5MZ3SZ9XRW9FKYGEZT0JDGEB8Y634C7R.miamicoin-token-v2',
  'SP1G48FZ4Y7JY8G2Z0N51QTCYGBQ6F4J43J77BQC0.dia-oracle', `${JING}.rfq-sbtc-stx-jing-v2-3`, 'SM1793C4R5PZ4NS4VQ4WMP7SKKYVH8JZEWSZ9HCCR.token-stx-v-1-2'])
  check(`${id} exists`, (await source(id)) !== null);

console.log('\n# DAO');
check('Direct Execute is an enabled extension', (await read(BASE, 'is-extension', [Cl.principal(DIRECT)])).v === true);
const required = (await read(DIRECT, 'get-signals-required')).v;
const approvers = [];
for (const a of APPROVERS) if ((await read(DIRECT, 'is-approver', [Cl.principal(a)])).v) approvers.push(a);
check(`approvers (${approvers.length} of the 5 known) reach the threshold ${required}`, BigInt(approvers.length) >= required, approvers.map((a) => a.slice(0, 7)).join(' '));
const sunset = await dataVar(DIRECT, 'sunsetBlock');
// ccd001 is Clarity 2: since Nakamoto its block-height is the tenure height (about one per Bitcoin block)
const tenure = BigInt(chain.tenure_height);
info('Epoch 4.1 (Clarity 7 only)', chain.burn_block_height >= EPOCH41 ? 'active' : `at burn block ${EPOCH41}, ${EPOCH41 - chain.burn_block_height} blocks away: until then a deploy is Clarity 6`);
check('Direct Execute sunset is ahead (tenure height)', sunset > tenure, `sunsetBlock ${sunset}, tenure ${tenure}, ${sunset - tenure} tenures (~${Number((sunset - tenure) / 144n)} days) left`);
const earlierRan = (await read(BASE, 'executed-at', [Cl.principal(EARLIER_PROPOSAL)])).v !== null;
check('the earlier proposal has not executed', !earlierRan, `${EARLIER_PROPOSAL}: ${(await read(DIRECT, 'get-signals', [Cl.principal(EARLIER_PROPOSAL)])).v} of ${required} signals`);
info('rewards treasury allows sBTC now', (await read(TREASURY, 'is-allowed', [Cl.principal(SBTC)])).s);

// ---- stage ----
const deployed = {};
for (const f of FILES) deployed[f] = await source(`${DEPLOYER}.${name(f)}`);
const count = Object.values(deployed).filter((s) => s !== null).length;
let stage = count === 0 ? 'predeploy' : 'deployed';
if (count === FILES.length && (await read(BASE, 'executed-at', [Cl.principal(PROPOSAL)])).v !== null) stage = 'activated';
console.log(`\n# stage: ${stage}`);

if (stage === 'predeploy') {
  const acct = await fetchJson(`/v2/accounts/${DEPLOYER}?proof=0`);
  const ustx = BigInt(acct.balance);
  let total = FILES.reduce((sum, f) => sum + minFee(f), 0n);
  info('minimum fees in micro-STX', `${FILES.map((f) => `${name(f)} ${minFee(f)}`).join(', ')}, total ${total}`);
  if (existsSync(PLAN)) {
    const txs = readFileSync(PLAN, 'utf8').split('- transaction-type: ').slice(1)
      .map((t) => Object.fromEntries([...t.matchAll(/^ +(contract-name|expected-sender|cost|path): *(\S+) *$/gm)].map((m) => [m[1], m[2]])));
    check('plan: the four contracts in order, from the deployer', txs.length === FILES.length
      && txs.every((t, i) => t['contract-name'] === name(FILES[i]) && t.path === FILES[i] && t['expected-sender'] === DEPLOYER));
    for (const f of FILES) {
      const cost = BigInt(txs.find((t) => t['contract-name'] === name(f))?.cost ?? 0);
      check(`plan: fee of ${name(f)} is enough`, cost >= minFee(f), `${cost}, minimum ${minFee(f)}`);
    }
    total = txs.reduce((sum, t) => sum + BigInt(t.cost ?? 0), 0n);
  } else info('plan', 'no deployments/default.mainnet-plan.yaml, so its fees are not checked');
  check(`deployer holds the fees of the four deploys, ${Number(total) / 1e6} STX`, ustx >= total,
    `${Number(ustx) / 1e6} STX, ${ustx >= total ? `${Number(ustx - total) / 1e6} left after the deploys` : `${Number(total - ustx) / 1e6} missing`}, nonce ${acct.nonce}`);
  for (const f of FILES) check(`${DEPLOYER}.${name(f)} is free`, deployed[f] === null);
} else {
  for (const f of FILES) {
    const id = `${DEPLOYER}.${name(f)}`, s = deployed[f];
    if (!check(`${id} deployed`, s !== null, s === null ? 'missing: deploy dev pay, vault, book, proposal in that order' : '')) continue;
    check(`${id} deployed bytes match the pin`, sha256(s) === PINS[f], sha256(s).slice(0, 12));
    const meta = await fetchJson(`/extended/v1/contract/${id}`);
    // Clarity 7 from Epoch 4.1 (burn block 979,500); a deploy before it is Clarity 6. Both are tested.
    check(`${id} is Clarity 7 (or 6 if deployed before Epoch 4.1)`, [6, 7].includes(meta.clarity_version), `clarity ${meta.clarity_version}, block ${meta.block_height}, tx ${meta.tx_id}`);
  }
  if (count === FILES.length) {
    const cfg = (await read(VAULT, 'get-config')).v, book = (await read(BOOK, 'get-info')).v;
    check('vault sends STX to this deployer\'s book', cfg['stx-destination'] === BOOK, cfg['stx-destination']);
    const dev = (await read(DEV_PAY, 'get-info')).v;
    check('developer pay vests at Bitcoin block 1,006,600', dev['vests-at'] === 1006600n, String(dev['vests-at']));
    info('developer pay holds', `${dev.held} micro-MIA; the book sent ${book['total-to-dev-mia']} of 20M`);
    check('vault binds market v6-5 and router v6-1', cfg['jing-market'] === `${JING}.markets-sbtc-stx-jing-v6-5` && cfg['jing-router'] === `${JING}.swap-router-sbtc-stx-jing-v6-1`);
    if (stage === 'deployed') {
      check('proposal has not executed', true);
      check('vault is not an extension yet', (await read(BASE, 'is-extension', [Cl.principal(VAULT)])).v === false);
      check('book par is still 0', book['par-scaled'] === 0n, `calculate-par now ${book['calculated-par']}`);
      check('no epoch yet (deposits need par)', book.epoch === 0n, `epoch ${book.epoch}`);
      check('vault Pyth fee budget is 0', cfg['pyth-fee-budget'] === 0n);
      const signals = (await read(DIRECT, 'get-signals', [Cl.principal(PROPOSAL)])).v;
      const signed = [];
      for (const a of approvers) if ((await read(DIRECT, 'has-signalled', [Cl.principal(PROPOSAL), Cl.principal(a)])).v) signed.push(a.slice(0, 7));
      info('signals', `${signals} of ${required}${signed.length ? ` (${signed.join(' ')})` : ''}`);
      info('approver call', `${DIRECT} direct-execute '${PROPOSAL}`);
    } else {
      info('executed at', (await read(BASE, 'executed-at', [Cl.principal(PROPOSAL)])).s);
      check('vault is an enabled extension', (await read(BASE, 'is-extension', [Cl.principal(VAULT)])).v === true);
      check('ccd013 is turned off', (await read(BASE, 'is-extension', [Cl.principal('SP2PABAF9FTAJYNFZH93XENAJ8FVY99RRM50D2JG9.ccd013-burn-to-exit-mia')])).v === false);
      const earlier = (await read(EARLIER_BOOK, 'get-info')).v;
      check('the earlier book has a par, so the earlier proposal cannot run', earlier['par-scaled'] > 0n, `par-scaled ${earlier['par-scaled']}`);
      check('the earlier book is paused', earlier.paused === true);
      check('the earlier vault is not an extension', (await read(BASE, 'is-extension', [Cl.principal(EARLIER_VAULT)])).v === false);
      check('rewards treasury allows sBTC', (await read(TREASURY, 'is-allowed', [Cl.principal(SBTC)])).v === true);
      check('book is unpaused', book.paused === false);
      check('epoch 1 is open', book.epoch === 1n, `closes at ${book['closes-at']}`);
      check('book par is set', book['par-scaled'] > 0n, `par-scaled ${book['par-scaled']}, ${(await read(BOOK, 'get-par-ustx-per-1m-mia')).s} uSTX per 1M MIA`);
      check('book minimum deposit is 10,000 MIA', book['min-deposit'] === 10000000000n, String(book['min-deposit']));
      for (const [k, want] of Object.entries(ACTIVATION)) check(`vault ${k} = ${want}`, cfg[k] === want, String(cfg[k]));
    }
  }
}
console.log(failed ? `\n${failed} check(s) failed` : '\nall checks passed');
process.exitCode = failed ? 1 : 0;
