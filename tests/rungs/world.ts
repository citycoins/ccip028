// Shared simnet world for the rung tests: a port of simulations/_mia-rung-setup.mjs.
//
// The stxer sims deploy book, vault, 10 rungs, dispatch and the proposal on a
// mainnet fork and execute CCIP-028 through the real DAO. Here the same
// contracts come from tests/.build/activation: base-dao, ccd001-direct-execute
// and the rewards treasury are the mainnet contracts (fresh state), MIA v2 is
// the strict mock ledger (no mint on transfer), and the holders are simnet
// wallets funded with MIA before activation. Regular sellers that fill the book
// are the harness's mock-book-seller contracts.
import { expect } from 'vitest';
import { appendFileSync, mkdirSync, writeFileSync } from 'fs';
import { basename } from 'path';
import { initSimnet } from '@stacks/clarinet-sdk';
import { Cl, cvToString } from '@stacks/transactions';

export const DAO = 'SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH';
export const BASE = `${DAO}.base-dao`, DIRECT = `${DAO}.ccd001-direct-execute`;
export const BPS = [250, 500, 750, 1000, 1500, 2000, 2500, 3000, 3500, 3750];
export const M = 1_000_000n, PS = 100_000_000n, ONE = 1_000_000n * M;
export const MANIFEST = 'tests/.build/activation/Clarinet.toml';
// MIA every holder starts with, and an idle supply held by the deployer that
// brings par near mainnet's order of magnitude (~0.002 uSTX per micro-MIA).
const HOLDER_MIA = 20_000_000n * M;
const IDLE_SUPPLY = 100_000_000_000n * M;

export function ok(v: string) { return v.startsWith('(ok'); }
export function near(e: bigint, tol: bigint) { return function n(v: any) { const d = BigInt(v) - e; return d <= tol && d >= -tol; }; }
export function uint(v: string) { const m = String(v).match(/u(\d+)/); if (!m) throw new Error(`not uint: ${v}`); return BigInt(m[1]); }
export function field(v: string, k: string) { const m = String(v).match(new RegExp(`\\(${k} u(\\d+)`)); return m ? BigInt(m[1]) : null; }
export function ask(amount: bigint, par: bigint, bps: number) { return (amount * par / PS) * (10000n - BigInt(bps)) / 10000n; }
export function alloc(pairs: [string, bigint][]) {
  return Cl.list(pairs.map(function a([r, amt]) { return Cl.tuple({ rung: Cl.principal(r), amount: Cl.uint(amt) }); }));
}
export function rungs(list: string[]) { return Cl.list(list.map(function p(r) { return Cl.principal(r); })); }
export function simProposal(body: string) {
  return `(impl-trait '${DAO}.proposal-trait.proposal-trait)\n(define-public (execute (sender principal))\n  (begin\n    ${body}\n    (ok true)\n  )\n)\n`;
}

const written = new Set<string>();

export async function world(extra: [string, string][] = []) {
  const sim = await initSimnet(MANIFEST, true, { trackCoverage: true, trackCosts: process.env.TEST_COSTS === '1' });
  const accounts = sim.getAccounts();
  const D = accounts.get('deployer')!;
  const APPROVERS = [1, 2, 3, 4, 5].map(function w(i) { return accounts.get(`wallet_${i}`)!; });
  // X, Y, Z as in the sims; two more members for the 5-member rescale test
  const X = accounts.get('wallet_6')!, Y = accounts.get('wallet_7')!, Z = accounts.get('wallet_8')!;
  const EXTRA = [accounts.get('wallet_4')!, accounts.get('wallet_5')!];
  const id = function id(name: string) { return `${D}.${name}`; };
  const BOOK = id('ccd015-redemption-book-mia-stx'), VAULT = id('ccd016-swap-vault-mia-v2');
  const PROPOSAL = id('ccip028-activate-mia-fair-redemption'), DISPATCH = id('mia-rung-dispatch');
  const R: Record<number, string> = Object.fromEntries(BPS.map(function r(b) { return [b, id(`mia-rung-${b}-v1`)]; }));
  const SELLERS = Array.from({ length: 51 }, function s(_, i) { return id(`mock-book-seller-${i}`); });
  let checks = 0;

  function check(label: string, actual: any, expected: any) {
    checks++;
    if (typeof expected === 'function') expect(expected(actual), `${label}: ${actual}`).toBe(true);
    else expect(String(actual), label).toBe(String(expected));
    return actual;
  }
  function raw(sender: string, contract: string, fn: string, args: any[] = []) {
    try { return cvToString(sim.callPublicFn(contract, fn, args, sender).result); }
    catch (e) { return `runtime-error: ${String((e as Error).message ?? e).slice(0, 200)}`; }
  }
  function call(label: string, sender: string, contract: string, fn: string, args: any[] = [], expected: any = ok) {
    return check(label, raw(sender, contract, fn, args), expected);
  }
  function read(contract: string, fn: string, args: any[] = []) {
    return cvToString(sim.callReadOnlyFn(contract, fn, args, D).result);
  }
  function mia(who: string) { return uint(read('mock-mia', 'get-balance', [Cl.principal(who)])); }
  function stx(who: string) { return sim.getAssetsMap().get('STX')?.get(who) ?? 0n; }
  function offer(who: string) { return read(BOOK, 'get-offer', [Cl.principal(who)]); }
  function offers() { return uint(read(BOOK, 'get-offer-count')); }
  function par() { return uint(read(BOOK, 'get-par-scaled')); }
  function advance(n: number) { sim.mineEmptyBurnBlocks(n); }
  function mint(who: string, amount: bigint) {
    expect(cvToString(sim.callPublicFn('mock-mia', 'mint', [Cl.uint(amount), Cl.principal(who)], D).result)).toBe('(ok true)');
  }
  function deploy(name: string, source: string) {
    const r = cvToString(sim.deployContract(name, source, { clarityVersion: 7 }, D).result);
    expect(['true', '(ok true)'], `deploy ${name}: ${r}`).toContain(r);
    return id(name);
  }
  function executeVia(proposal: string) {
    for (const who of APPROVERS) {
      if (read(BASE, 'executed-at', [Cl.principal(proposal)]) !== 'none') break;
      call(`signal ${proposal.split('.')[1]} by ${who.slice(0, 6)}`, who, DIRECT, 'direct-execute', [Cl.principal(proposal)]);
    }
    check(`${proposal.split('.')[1]} executed`, read(BASE, 'executed-at', [Cl.principal(proposal)]), function e(v: string) { return v.startsWith('(some'); });
  }
  // STX lands in the book, X crosses, then the 2-burn-block cooldown passes.
  function fill(label: string, ustx: bigint) {
    expect(sim.transferSTX(ustx, BOOK, D).result.type, `${label}: STX lands in the book`).toBe('ok');
    call(`${label}: cross`, X, BOOK, 'cross-book');
    advance(2);
  }
  function initAll(skip: number[] = []) {
    for (const bps of BPS) if (!skip.includes(bps)) call(`init ${bps}`, Z, R[bps], 'initialize', [Cl.uint(bps)]);
  }
  function sendStx(amount: bigint, to: string) {
    expect(sim.transferSTX(amount, to, D).result.type).toBe('ok');
  }
  // count() ends every test: it also writes the test's coverage for
  // `npm run coverage` (first write per file this run replaces a stale report)
  function count() {
    const out = `tests/.build/reports/rungs/${basename(expect.getState().testPath ?? 'rungs')}.lcov`;
    mkdirSync('tests/.build/reports/rungs', { recursive: true });
    if (written.has(out)) appendFileSync(out, sim.collectReport(false, '').coverage);
    else { writeFileSync(out, sim.collectReport(false, '').coverage); written.add(out); }
    return checks;
  }

  // The DAO: Direct Execute with the 5 approvers and threshold 3, as in the
  // activation suite, but with a far sunset (like mainnet's) instead of the
  // suite's 1000 blocks: these tests mine past the 432-block cross delay and
  // then still execute proposals.
  const bootstrap = deploy('rung-bootstrap', `(impl-trait '${DAO}.proposal-trait.proposal-trait)
(define-private (enable (who principal)) (contract-call? '${DIRECT} set-approver who true))
(define-public (execute (sender principal))
  (begin
    (asserts! (is-eq contract-caller '${BASE}) (err u1))
    (try! (contract-call? '${BASE} set-extension '${DIRECT} true))
    (map enable (list ${APPROVERS.map(function q(a) { return `'${a}`; }).join(' ')}))
    (try! (contract-call? '${DIRECT} set-signals-required u3))
    (try! (contract-call? '${DIRECT} set-sunset-block (+ stacks-block-height u1000000)))
    (ok true)))
`);
  expect(cvToString(sim.callPublicFn(BASE, 'construct', [Cl.principal(bootstrap)], DAO).result)).toMatch(/^\(ok /);
  for (const who of [X, Y, Z, ...EXTRA]) mint(who, HOLDER_MIA);
  mint(D, IDLE_SUPPLY);
  const deployed = extra.map(function d([name, source]) { return deploy(name, source); });

  return {
    sim, D, X, Y, Z, EXTRA, APPROVERS, BOOK, VAULT, PROPOSAL, DISPATCH, R, SELLERS, deployed,
    check, raw, call, read, mia, stx, offer, offers, par, advance, mint, deploy, executeVia, fill, initAll, sendStx, count,
  };
}
