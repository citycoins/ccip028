import fs from 'node:fs';
import { Cl, cvToString, deserializeCV } from '@stacks/transactions';
import { SimulationBuilder, getSimulationResult, submitSimulationSteps, callContract } from 'stxer';

export const NODE = process.env.STACKS_API_URL || 'https://api.hiro.so';
export const DAO = 'SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH';
export const BASE = `${DAO}.base-dao`, DIRECT = `${DAO}.ccd001-direct-execute`;
export const MIA = 'SP1H1733V5MZ3SZ9XRW9FKYGEZT0JDGEB8Y634C7R.miamicoin-token-v2';
export const APPROVERS = ['SP7DGES13508FHRWS1FB0J3SZA326FP6QRMB6JDE', 'SP3YYGCGX1B62CYAH4QX7PQE63YXG7RDTXD8BQHJQ',
  'SPN4Y5QPGQA8882ZXW90ADC2DHYXMSTN8VAR8C3X', 'SP2R0DQYR7XHD161SH2GK49QRP1YSV7HE9JSG7W6G', 'SP372JVX6EWE2M0XPA84MWZYRRG2M6CAC4VVC12V1'];
export const X = 'SP3HXJJMJQ06GNAZ8XWDN1QM48JEDC6PP6W3YZPZJ', Y = 'SP22WH53NS94VR6N145ZX77BK4S0EWFBE41VW3Z6B', Z = 'SP1FJ0MY8M18KZF43E85WJN48SDXYS1EC4BCQW02S';
export const FUNDER = process.env.STX_FUNDER || 'SP2XXSW2KPPTY7KJDYS9RQ868D7JH58QSZKK8KXAV';
export const D = 'SP102V8P0F7JX67ARQ77WEA3D3CFB5XW39REDT0AM';
export const BOOK = `${D}.ccd015-redemption-book-mia-stx`;
export const PROPOSAL = `${D}.ccip028-activate-mia-fair-redemption`;
export const BPS = [250, 500, 750, 1000, 1500, 2000, 2500, 3000, 3500, 3750];
export const R = Object.fromEntries(BPS.map(function r(b) { return [b, `${D}.mia-rung-${b}-v1`]; }));
export const DISPATCH = `${D}.mia-rung-dispatch`, SEND = `${D}.sim-stx-send`;
export const M = 1000000n, PS = 100000000n, ONE = 1000000n * M;

const PROPOSAL_HEAD = "(impl-trait 'SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.proposal-trait.proposal-trait)\n";

export function simProposal(body) {
  return `${PROPOSAL_HEAD}(define-public (execute (sender principal))\n  (begin\n    ${body}\n    (ok true)\n  )\n)\n`;
}

export function makeSim(name) {
  const out = `simulations/results/${name}`;
  fs.mkdirSync(out, { recursive: true });
  const report = { status: 'running', checks: [] };
  const s = { sid: null, report };
  function save() { fs.writeFileSync(`${out}/result.json`, JSON.stringify(report, null, 2) + '\n'); }
  s.check = function check(label, actual, expected) {
    const pass = typeof expected === 'function' ? expected(actual) : String(actual) === String(expected);
    report.checks.push({ label, actual: String(actual), pass }); save();
    console.log(`${pass ? 'PASS' : 'FAIL'} ${label}: ${actual}`);
    if (!pass) throw new Error(`${label}: ${actual}`);
    return actual;
  };
  s.read = async function read(contract, code) {
    const r = await submitSimulationSteps(s.sid, { steps: [{ Eval: [D, '', contract, code] }] });
    const st = r.steps[0].Result ?? r.steps[0];
    if (st?.Eval && 'Ok' in st.Eval) return cvToString(deserializeCV(st.Eval.Ok));
    throw new Error(JSON.stringify(st));
  };
  s.raw = async function raw(sender, contract, fn, args = []) {
    const r = await callContract(s.sid, { sender, contract, functionName: fn, functionArgs: args, fee: 0 });
    return r.vmError || (r.pcAborted ? 'pc-aborted' : r.result);
  };
  s.call = async function call(label, sender, contract, fn, args = [], expected = ok) {
    return s.check(label, await s.raw(sender, contract, fn, args), expected);
  };
  s.advance = async function advance(n) {
    const r = await submitSimulationSteps(s.sid, { steps: [{ AdvanceBlocks: { bitcoin_blocks: n, stacks_blocks_per_bitcoin: 1 } }] });
    const st = r.steps[0].Result ?? r.steps[0];
    if (!st?.AdvanceBlocks?.Ok) throw new Error(JSON.stringify(st).slice(0, 500));
  };
  s.mia = async function mia(who) { return uint(await s.read(MIA, `(get-balance '${who})`)); };
  s.stx = async function stx(who) { return uint(await s.read(BOOK, `(stx-get-balance '${who})`)); };
  s.offer = async function offer(who) { return s.read(BOOK, `(get-offer '${who})`); };
  s.executeVia = async function executeVia(proposal) {
    for (const who of APPROVERS) {
      if ((await s.read(BASE, `(executed-at '${proposal})`)) !== 'none') break;
      await s.call(`signal ${proposal.split('.')[1]} by ${who.slice(0, 6)}`, who, DIRECT, 'direct-execute', [Cl.principal(proposal)]);
    }
    s.check(`${proposal.split('.')[1]} executed`, await s.read(BASE, `(executed-at '${proposal})`), function e(v) { return v.startsWith('(some'); });
  };
  s.fill = async function fill(label, ustx) {
    await s.call(`${label}: STX lands in the book`, FUNDER, SEND, 'send', [Cl.uint(ustx), Cl.principal(BOOK)]);
    await s.call(`${label}: cross`, X, BOOK, 'cross-book');
    await s.advance(2);
  };
  s.setup = async function setup(extra = []) {
    const tip = (await (await fetch(`${NODE}/extended/v1/block?limit=1`)).json()).results[0];
    const rung = src('contracts/rungs/mia-rung.clar');
    let b = SimulationBuilder.new({ stacksNodeAPI: NODE }).useBlockHeight(tip.height).withSender(D);
    b = b.addContractDeploy({ contract_name: 'ccd015-redemption-book-mia-stx', source_code: src('contracts/extensions/ccd015-redemption-book-mia-stx.clar') });
    b = b.addContractDeploy({ contract_name: 'ccd016-swap-vault-mia-v2', source_code: src('contracts/extensions/ccd016-swap-vault-mia-v2.clar') });
    for (const bps of BPS) b = b.addContractDeploy({ contract_name: `mia-rung-${bps}-v1`, source_code: rung });
    b = b.addContractDeploy({ contract_name: 'mia-rung-dispatch', source_code: src('contracts/rungs/mia-rung-dispatch.clar') });
    b = b.addContractDeploy({ contract_name: 'ccip028-activate-mia-fair-redemption', source_code: src('contracts/proposals/ccip028-activate-mia-fair-redemption.clar') });
    b = b.addContractDeploy({ contract_name: 'sim-stx-send', source_code: '(define-public (send (amount uint) (to principal)) (stx-transfer? amount tx-sender to))\n' });
    for (const [name, code] of extra) b = b.addContractDeploy({ contract_name: name, source_code: code });
    s.sid = await b.run();
    report.url = `https://stxer.xyz/simulations/mainnet/${s.sid}`; report.parentHeight = tip.height; console.log(report.url); save();
    const res = await getSimulationResult(s.sid);
    for (const [i, st] of res.steps.entries()) {
      const t = st.Result?.Transaction?.Ok;
      s.check(`deploy #${i}`, t && !t.vm_error ? cvToString(deserializeCV(t.result)) : JSON.stringify(st.Result).slice(0, 400), function d(v) { return v === 'true' || v === '(ok true)'; });
    }
  };
  s.initAll = async function initAll(skip = []) {
    for (const bps of BPS) if (!skip.includes(bps)) await s.call(`init ${bps}`, Z, R[bps], 'initialize', [Cl.uint(bps)]);
  };
  s.done = function done() {
    report.status = 'passed'; save();
    console.log(`PASS ${report.checks.length}/${report.checks.length} ${report.url}`);
  };
  s.fail = function fail(e) { report.status = 'failed'; report.error = String(e.stack || e); save(); console.error(e); process.exitCode = 1; };
  return s;
}

export function ok(v) { return v.startsWith('(ok'); }
export function near(e, tol) { return function n(v) { const d = BigInt(v) - e; return d <= tol && d >= -tol; }; }
export function uint(v) { const m = String(v).match(/u(\d+)/); if (!m) throw new Error(`not uint: ${v}`); return BigInt(m[1]); }
export function field(v, k) { const m = String(v).match(new RegExp(`\\(${k} u(\\d+)`)); return m ? BigInt(m[1]) : null; }
export function ask(amount, par, bps) { return (amount * par / PS) * (10000n - BigInt(bps)) / 10000n; }
export function alloc(pairs) { return Cl.list(pairs.map(function a([r, amt]) { return Cl.tuple({ rung: Cl.principal(r), amount: Cl.uint(amt) }); })); }
export function src(path) { return fs.readFileSync(path, 'utf8'); }
