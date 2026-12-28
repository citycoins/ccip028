// _chain.mjs: what the ccd015 pool-book bots share: reading the chain, the
// local copy of the book's clearing rule, sending a round of transactions.
//
// A reader is { ro(contractId, fn, cvArgs) -> CV, stx(principal) -> bigint,
// burnHeight() -> bigint }. hiroReader() reads mainnet through the Hiro API;
// the sims pass a reader over a stxer fork.
import { Cl, Pc, PostConditionMode, cvToJSON, cvToHex, hexToCV, makeContractCall, broadcastTransaction,
  getAddressFromPrivateKey, fetchNonce } from '@stacks/transactions';

export const MIA = 'SP1H1733V5MZ3SZ9XRW9FKYGEZT0JDGEB8Y634C7R.miamicoin-token-v2';
// the CCIP-028 deployer (DEPLOYER), or the book and vault themselves (BOOK, VAULT)
export const DEPLOYER = process.env.DEPLOYER;
export const BOOK = process.env.BOOK || (DEPLOYER && `${DEPLOYER}.ccd015-redemption-book-mia-stx`);
export const VAULT = process.env.VAULT || (DEPLOYER && `${DEPLOYER}.ccd016-swap-vault-mia-v2`);
export function requireContracts() {
  if (!BOOK || !VAULT) throw new Error('set DEPLOYER (or BOOK and VAULT) to the CCIP-028 deployment');
}
export const PAR_SCALE = 100000000n, POOL_COUNT = 50, STEP_BPS = 100n, BPS = 10000n;
export const MAX_PER_TRANSACTION = 10000000n * 1000000n; // 10M MIA per deposit

export const split = (id) => id.split('.');
export const j = (cv) => cvToJSON(cv);
export const u = (x) => BigInt(x.value);
export const min = (a, b) => (a < b ? a : b);
export const sleep = (ms) => new Promise((ok) => setTimeout(ok, ms));
export const fmt = (micro) => (Number(micro) / 1e6).toLocaleString('en-US', { maximumFractionDigits: 6 });

export function hiroReader(api = process.env.STACKS_API_URL || 'https://api.hiro.so') {
  async function get(path, opt) {
    for (let i = 0; ; i++) {
      const r = await fetch(`${api}${path}`, opt);
      if (r.ok) return r.json();
      if ((r.status === 429 || r.status >= 500) && i < 5) { await sleep(2000 * (i + 1)); continue; }
      throw new Error(`HTTP ${r.status} ${path}: ${(await r.text()).slice(0, 200)}`);
    }
  }
  return {
    api, get,
    async ro(id, fn, args) {
      const [a, n] = split(id);
      const r = await get(`/v2/contracts/call-read/${a}/${n}/${fn}`, { method: 'POST', headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ sender: a, arguments: args.map(cvToHex) }) });
      if (!r.okay) throw new Error(`${id}.${fn}: ${r.cause}`);
      return hexToCV(r.result);
    },
    async stx(who) { return BigInt((await get(`/v2/accounts/${who}?proof=0`)).balance); },
    async burnHeight() { return BigInt((await get('/v2/info')).burn_block_height); },
  };
}

// ---- the book ---------------------------------------------------------------

export async function readBook(reader, book = BOOK) {
  const info = j(await reader.ro(book, 'get-info', [])).value;
  // get-pools lists the cheapest pool (49) first
  const listed = j(await reader.ro(book, 'get-pools', [])).value.map(u);
  const pools = Array.from({ length: POOL_COUNT }, (_, t) => listed[POOL_COUNT - 1 - t]);
  return {
    paused: info.paused.value, minDeposit: u(info['min-deposit']), par: u(info['par-scaled']),
    budget: u(info['budget-ustx']), owed: u(info['owed-ustx']), epoch: u(info.epoch), closesAt: u(info['closes-at']),
    frozen: info.frozen.value, pools,
  };
}

export async function readPosition(reader, owner, book = BOOK) {
  const p = j(await reader.ro(book, 'get-position', [Cl.principal(owner)]));
  if (!p.value) return null;
  const v = p.value.value;
  // fillsLeft: more than 50 fills behind, `mia` and `ustx` are only what the next claim leaves and pays
  return { pool: Number(v.pool.value), mia: u(v.mia), ustx: u(v.ustx), fillsLeft: u(v['fills-left']) };
}

export const poolPrice = (par, t) => (par * (BPS - BigInt(t) * STEP_BPS)) / BPS;

const MIN_POOL_MIA = 1_000_000n; // the book skips pools under 1 MIA (rounding dust)
const MIN_CLEAR_USTX = 1_000_000n; // and buys nothing with less than 1 STX

// The book's clear, off-chain: cheapest pool first; the clearing pool is the
// most expensive one reached and may fill partly; everyone gets its price.
// Returns { level, price, fills[t] }.
export function clearLocal(pools, par, budget) {
  const scaled = budget < MIN_CLEAR_USTX ? 0n : budget * PAR_SCALE;
  let cum = 0n, level = null, fill = 0n;
  for (let t = POOL_COUNT - 1; t >= 0; t--) {
    const q = pools[t], p = poolPrice(par, t);
    if (q < MIN_POOL_MIA || p === 0n) continue;
    if ((cum + q) * p <= scaled) { cum += q; level = t; fill = q; continue; }
    const cap = scaled / p;
    if (cap > cum) { level = t; fill = cap - cum; }
    break;
  }
  const fills = pools.map((q, t) => (level === null || t < level || q < MIN_POOL_MIA ? 0n : t === level ? fill : q));
  return { level, price: level === null ? 0n : poolPrice(par, level), fills };
}

// ---- sending ----------------------------------------------------------------

// allow mode (the book pays STX out to sellers), but nothing may leave `who`
export function noOutflow(who) {
  return { mode: PostConditionMode.Allow, pcs: [Pc.principal(who).willSendEq(0).ustx(), Pc.principal(who).willSendEq(0).ft(MIA, 'miamicoin')] };
}

// Send a round with consecutive nonces, then wait for each transaction to
// leave the mempool. Resolves to true when all of them succeeded.
export async function send(calls, key, feeUstx, api = process.env.STACKS_API_URL || 'https://api.hiro.so', log = console.log) {
  const sender = getAddressFromPrivateKey(key, 'mainnet');
  let nonce = await fetchNonce({ address: sender, network: 'mainnet' });
  const txids = [];
  let ok = true;
  for (const c of calls) {
    const [contractAddress, contractName] = split(c.contract);
    const tx = await makeContractCall({ contractAddress, contractName, functionName: c.fn, functionArgs: c.args, senderKey: key,
      network: 'mainnet', nonce, fee: feeUstx, postConditionMode: c.mode, postConditions: c.pcs });
    const r = await broadcastTransaction({ transaction: tx, network: 'mainnet' });
    if (r.error) { log(`  ${c.label}: rejected: ${r.error} ${r.reason || ''}`); ok = false; break; }
    log(`  sent ${c.label} nonce ${nonce}: ${r.txid}`);
    txids.push([c.label, r.txid]);
    nonce += 1n;
  }
  for (const [label, txid] of txids) {
    for (let t = 0; ; t++) {
      const r = await fetch(`${api}/extended/v1/tx/0x${txid.replace(/^0x/, '')}`).then((x) => (x.ok ? x.json() : {})).catch(() => ({}));
      if (r.tx_status && r.tx_status !== 'pending') {
        log(`  ${label}: ${r.tx_status} ${r.tx_result?.repr || ''}`);
        ok &&= r.tx_status === 'success';
        break;
      }
      if (t > 360) throw new Error(`${label} ${txid} still pending after an hour`);
      await sleep(10000);
    }
  }
  return ok;
}
