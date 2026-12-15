import fs from 'node:fs';
import { Cl, cvToString, deserializeCV } from '@stacks/transactions';
import { SimulationBuilder, getSimulationResult, submitSimulationSteps, callContract } from 'stxer';

const NODE = process.env.STACKS_API_URL || 'https://api.hiro.so';
const OUT = process.env.SIM_RESULTS_DIR || 'simulations/results/mia-rung-edges';
const DAO = 'SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH';
const BASE = `${DAO}.base-dao`, DIRECT = `${DAO}.ccd001-direct-execute`;
const MIA = 'SP1H1733V5MZ3SZ9XRW9FKYGEZT0JDGEB8Y634C7R.miamicoin-token-v2';
const APPROVERS = ['SP7DGES13508FHRWS1FB0J3SZA326FP6QRMB6JDE', 'SP3YYGCGX1B62CYAH4QX7PQE63YXG7RDTXD8BQHJQ',
  'SPN4Y5QPGQA8882ZXW90ADC2DHYXMSTN8VAR8C3X', 'SP2R0DQYR7XHD161SH2GK49QRP1YSV7HE9JSG7W6G', 'SP372JVX6EWE2M0XPA84MWZYRRG2M6CAC4VVC12V1'];
const X = 'SP3HXJJMJQ06GNAZ8XWDN1QM48JEDC6PP6W3YZPZJ', Y = 'SP22WH53NS94VR6N145ZX77BK4S0EWFBE41VW3Z6B', Z = 'SP1FJ0MY8M18KZF43E85WJN48SDXYS1EC4BCQW02S';
const FUNDER = process.env.STX_FUNDER || 'SP2XXSW2KPPTY7KJDYS9RQ868D7JH58QSZKK8KXAV';
const D = 'SP102V8P0F7JX67ARQ77WEA3D3CFB5XW39REDT0AM';
const BOOK = `${D}.ccd015-redemption-book-mia-stx`;
const PROPOSAL = `${D}.ccip028-activate-mia-fair-redemption`;
const BPS = [250, 500, 750, 1000, 1500, 2000, 2500, 3000, 3500, 3750];
const R = Object.fromEntries(BPS.map(function r(b) { return [b, `${D}.mia-rung-${b}-v1`]; }));
const DISPATCH = `${D}.mia-rung-dispatch`, SEND = `${D}.sim-stx-send`;
const M = 1000000n, PS = 100000000n, ONE = 1000000n * M;

fs.mkdirSync(OUT, { recursive: true });
const report = { status: 'running', checks: [] };
let sid;
function save() { fs.writeFileSync(`${OUT}/result.json`, JSON.stringify(report, null, 2) + '\n'); }
function check(label, actual, expected) {
  const pass = typeof expected === 'function' ? expected(actual) : String(actual) === String(expected);
  report.checks.push({ label, actual: String(actual), pass }); save();
  console.log(`${pass ? 'PASS' : 'FAIL'} ${label}: ${actual}`);
  if (!pass) throw new Error(`${label}: ${actual}`);
  return actual;
}
function ok(v) { return v.startsWith('(ok'); }
function near(e, tol) { return function n(v) { const d = BigInt(v) - e; return d <= tol && d >= -tol; }; }
function uint(v) { const m = String(v).match(/u(\d+)/); if (!m) throw new Error(`not uint: ${v}`); return BigInt(m[1]); }
function field(v, k) { const m = String(v).match(new RegExp(`\\(${k} u(\\d+)`)); return m ? BigInt(m[1]) : null; }
function p(c) { return Cl.principal(c); }
function alloc(pairs) { return Cl.list(pairs.map(function a([r, amt]) { return Cl.tuple({ rung: p(r), amount: Cl.uint(amt) }); })); }
function src(path) { return fs.readFileSync(path, 'utf8'); }
async function read(contract, code) {
  const r = await submitSimulationSteps(sid, { steps: [{ Eval: [D, '', contract, code] }] });
  const s = r.steps[0].Result ?? r.steps[0];
  if (s?.Eval && 'Ok' in s.Eval) return cvToString(deserializeCV(s.Eval.Ok));
  throw new Error(JSON.stringify(s));
}
async function raw(sender, contract, fn, args = []) {
  const r = await callContract(sid, { sender, contract, functionName: fn, functionArgs: args, fee: 0 });
  return r.vmError || (r.pcAborted ? 'pc-aborted' : r.result);
}
async function call(label, sender, contract, fn, args = [], expected = ok) {
  return check(label, await raw(sender, contract, fn, args), expected);
}
async function advance(n) {
  const r = await submitSimulationSteps(sid, { steps: [{ AdvanceBlocks: { bitcoin_blocks: n, stacks_blocks_per_bitcoin: 1 } }] });
  const s = r.steps[0].Result ?? r.steps[0];
  if (!s?.AdvanceBlocks?.Ok) throw new Error(JSON.stringify(s).slice(0, 500));
}
async function mia(who) { return uint(await read(MIA, `(get-balance '${who})`)); }
async function stx(who) { return uint(await read(BOOK, `(stx-get-balance '${who})`)); }
async function offer(who) { return read(BOOK, `(get-offer '${who})`); }
function ask(amount, par, bps) { return (amount * par / PS) * (10000n - BigInt(bps)) / 10000n; }
async function fill(label, ustx) {
  await call(`${label}: STX lands in the book`, FUNDER, SEND, 'send', [Cl.uint(ustx), p(BOOK)]);
  await call(`${label}: cross`, X, BOOK, 'cross-book');
  await advance(2);
}

async function main() {
  const tip = (await (await fetch(`${NODE}/extended/v1/block?limit=1`)).json()).results[0];
  const holders = (await (await fetch(`${NODE}/extended/v1/tokens/ft/${MIA}::miamicoin/holders?limit=200`)).json()).results
    .filter(function h(x) { return BigInt(x.balance) >= 200000n * M && !x.address.includes('.') && ![X, Y, Z].includes(x.address); })
    .map(function a(x) { return x.address; });
  const rung = src('contracts/rungs/mia-rung.clar');
  let b = SimulationBuilder.new({ stacksNodeAPI: NODE }).useBlockHeight(tip.height).withSender(D);
  b = b.addContractDeploy({ contract_name: 'ccd015-redemption-book-mia-stx', source_code: src('contracts/extensions/ccd015-redemption-book-mia-stx.clar') });
  b = b.addContractDeploy({ contract_name: 'ccd016-swap-vault-mia-v2', source_code: src('contracts/extensions/ccd016-swap-vault-mia-v2.clar') });
  for (const bps of BPS) b = b.addContractDeploy({ contract_name: `mia-rung-${bps}-v1`, source_code: rung });
  b = b.addContractDeploy({ contract_name: 'mia-rung-dispatch', source_code: src('contracts/rungs/mia-rung-dispatch.clar') });
  b = b.addContractDeploy({ contract_name: 'ccip028-activate-mia-fair-redemption', source_code: src('contracts/proposals/ccip028-activate-mia-fair-redemption.clar') });
  b = b.addContractDeploy({ contract_name: 'sim-stx-send', source_code: '(define-public (send (amount uint) (to principal)) (stx-transfer? amount tx-sender to))\n' });
  sid = await b.run();
  report.url = `https://stxer.xyz/simulations/mainnet/${sid}`; report.parentHeight = tip.height; console.log(report.url); save();
  const res = await getSimulationResult(sid);
  for (const [i, s] of res.steps.entries()) {
    const t = s.Result?.Transaction?.Ok;
    check(`deploy #${i}`, t && !t.vm_error ? cvToString(deserializeCV(t.result)) : JSON.stringify(s.Result).slice(0, 400), function d(v) { return v === 'true' || v === '(ok true)'; });
  }
  for (const bps of BPS) await call(`init ${bps}`, Z, R[bps], 'initialize', [Cl.uint(bps)]);

  // 1. dispatch negatives
  await call('dispatch: empty list -> u29101', X, DISPATCH, 'deposit', [Cl.uint(M), Cl.list([])], '(err u29101)');
  await call('dispatch: sum < total -> u29102', X, DISPATCH, 'deposit', [Cl.uint(3n * M), alloc([[R[250], M]])], '(err u29102)');
  await call('dispatch: sum > total -> u29102', X, DISPATCH, 'deposit', [Cl.uint(M), alloc([[R[250], M], [R[500], M]])], '(err u29102)');
  await call('dispatch: zero allocation -> u29103', X, DISPATCH, 'deposit', [Cl.uint(M), alloc([[R[250], M], [R[500], 0n]])], '(err u29103)');
  await call('dispatch: non-rung -> u29104', X, DISPATCH, 'deposit', [Cl.uint(M), alloc([[BOOK, M]])], function e(v) { return v !== '(ok u1000000)'; });
  await call('dispatch: duplicate -> u29105', X, DISPATCH, 'deposit', [Cl.uint(2n * M), alloc([[R[250], M], [R[250], M]])], '(err u29105)');
  await call('dispatch: withdraw with no position -> u7006', X, DISPATCH, 'withdraw', [alloc([[R[250], M]])], '(err u7006)');
  await call('rung: deposit below MIN_DEPOSIT (1k MIA) -> u7005', X, R[250], 'deposit', [Cl.uint(1000n * M - 1n)], '(err u7005)');

  for (const who of APPROVERS) {
    if ((await read(BASE, `(executed-at '${PROPOSAL})`)) !== 'none') break;
    await call(`signal ${who}`, who, DIRECT, 'direct-execute', [p(PROPOSAL)]);
  }
  check('CCIP-028 executed with empty rungs', await read(BASE, `(executed-at '${PROPOSAL})`), function s(v) { return v.startsWith('(some'); });
  const par = uint(await read(BOOK, '(get-par-scaled)'));
  await advance(1008);

  // 2. three members at different fill levels (10% rung)
  const r10 = R[1000], one = 1000000n * M;
  await call('X joins 10% rung with 1M', X, r10, 'deposit', [Cl.uint(one)]);
  check('10% rung placed 1M after par', field(await offer(r10), 'amount'), one);
  const x0 = await stx(X);
  await fill('fill 1 (half of X)', ask(one, par, 1000) / 2n);
  check('10% rung half filled', field(await offer(r10), 'amount'), near(one / 2n, 2n * M));
  await call('Y joins with 1M after fill 1', Y, r10, 'deposit', [Cl.uint(one)]);
  const before2 = field(await offer(r10), 'amount');
  check('offer = X rest + Y', before2, near(one / 2n + one, 2n * M));
  const fill2 = ask(before2, par, 1000) / 2n;
  await fill('fill 2 (half of X rest + Y)', fill2);
  await call('Z joins with 1M after fill 2', Z, r10, 'deposit', [Cl.uint(one)]);
  const x1 = await mia(X), y1 = await mia(Y), z1 = await mia(Z), ys = await stx(Y), zs = await stx(Z);
  await call('X withdraws all', X, r10, 'withdraw', [Cl.uint(10000000n * M)]);
  await call('Y withdraws all', Y, r10, 'withdraw', [Cl.uint(10000000n * M)]);
  await call('Z withdraws all', Z, r10, 'withdraw', [Cl.uint(10000000n * M)]);
  check('X gets 1/4 of its 1M back as MIA', (await mia(X)) - x1, near(one / 4n, 1n * M));
  check('Y gets 1/2 of its 1M back as MIA', (await mia(Y)) - y1, near(one / 2n, 1n * M));
  check('Z gets its full 1M back', (await mia(Z)) - z1, near(one, 2n));
  check('X STX = fill 1 + 1/3 of fill 2', (await stx(X)) - x0, near(ask(one, par, 1000) / 2n + fill2 / 3n, 2000000n));
  check('Y STX = 2/3 of fill 2', (await stx(Y)) - ys, near(fill2 * 2n / 3n, 2000000n));
  check('Z STX = 0', (await stx(Z)) - zs, 0n);
  check('10% rung empty', await mia(r10), function z(v) { return v <= 2n; });

  // 3. sell-out, then a fresh round
  const r20 = R[2000];
  await call('X joins 20% rung with 1M', X, r20, 'deposit', [Cl.uint(one)]);
  const xs20 = await stx(X);
  await fill('fill 20% rung completely', ask(one, par, 2000));
  check('20% rung sold out', await offer(r20), 'none');
  await call('Y deposits into the sold-out rung: new round', Y, r20, 'deposit', [Cl.uint(one)], function e(v) { return v.includes('(epoch u1)'); });
  check('new round placed 1M', field(await offer(r20), 'amount'), one);
  await call('X claims the old round', X, r20, 'claim', [], function c(v) { return v.startsWith('(ok'); });
  check('X STX from the sold-out round', (await stx(X)) - xs20, near(ask(one, par, 2000), 10n));
  await call('X has no position left -> u7006', X, r20, 'withdraw', [Cl.uint(M)], '(err u7006)');
  const y20 = await mia(Y);
  await call('Y withdraws its round', Y, r20, 'withdraw', [Cl.uint(10000000n * M)]);
  check('Y gets its full 1M, none of X old fills', (await mia(Y)) - y20, near(one, 2n));

  // 4. full book: a seated rung is never evicted
  const r25 = R[250];
  await call('X joins 2.5% rung with 1M', X, r25, 'deposit', [Cl.uint(one)]);
  const cheap = 100000n * M, cheapAsk = cheap * par / PS / 2n;
  let placed = 0;
  for (const h of holders) {
    if (Number(uint(await read(BOOK, '(get-offer-count)'))) >= 41) break;
    if (ok(await raw(h, BOOK, 'place-offer', [Cl.uint(cheap), Cl.uint(cheapAsk)]))) placed++;
  }
  check('book full: rung + 40 regular offers at 50% par', uint(await read(BOOK, '(get-offer-count)')), 41n);
  const newcomer = holders[placed + 5];
  await call('regular offer cheaper than the rung but not than the worst regular -> u15003', newcomer, BOOK, 'place-offer', [Cl.uint(cheap), Cl.uint(cheapAsk * 9n / 5n)], '(err u15003)');
  await call('regular offer at 40% par evicts a regular, not the rung', newcomer, BOOK, 'place-offer', [Cl.uint(cheap), Cl.uint(cheap * par / PS * 2n / 5n)]);
  check('rung still in the full book', field(await offer(r25), 'amount'), one);
  check('book still rung + 40', uint(await read(BOOK, '(get-offer-count)')), 41n);
  await call('Y fills the 5% rung into the full book', Y, R[500], 'deposit', [Cl.uint(ONE)]);
  check('a rung priced worse than every regular still gets in', field(await offer(R[500]), 'amount'), ONE);
  check('book = 2 rungs + 40 regular', uint(await read(BOOK, '(get-offer-count)')), 42n);
  check('newcomer in the book', field(await offer(newcomer), 'amount'), cheap);

  report.status = 'passed'; save();
  console.log(`PASS ${report.checks.length}/${report.checks.length} ${report.url}`);
}
main().catch(function fail(e) { report.status = 'failed'; report.error = String(e.stack || e); save(); console.error(e); process.exitCode = 1; });
