// claim-bot.mjs: pay sellers their STX after each ccd015 pool-book clear.
//
//   node bots/claim-bot.mjs                dry run: list what would be claimed
//   node bots/claim-bot.mjs --broadcast    claim now, then after every clear
//
// `claim-many` (anyone) pays each listed owner the STX their position earned;
// the STX only ever goes to the owner, so the bot pays the fees and nothing
// else (its transactions carry post-conditions that nothing leaves the bot).
// Each round:
//   1. the epoch has closed: fuel-fair-book (if the vault holds STX) and
//      clear, unless NO_CLEAR=1 (then it waits for someone else to clear);
//   2. sellers with at least MIN_CLAIM_USTX (default 1 STX) earned: claim-many,
//      50 owners per transaction. A seller more than 50 fills behind is claimed
//      for again in the next round, until none is left;
//   3. otherwise wait POLL_SECS (300).
//
// Sellers come from the book's own `deposit` events (Hiro API); a position
// can only exist after a deposit, so no seller is missed.
//
// Env: STACKS_PRIVATE_KEY (for --broadcast; any funded address), FEE_USTX
// per transaction (30000), MIN_CLAIM_USTX, NO_CLEAR, POLL_SECS,
// DEPLOYER / BOOK / VAULT, STACKS_API_URL.
import { Cl, getAddressFromPrivateKey, hexToCV, cvToJSON } from '@stacks/transactions';
import { BOOK, VAULT, j, u, fmt, sleep, hiroReader, requireContracts, readBook, readPosition, noOutflow, send } from './_chain.mjs';

export const DEFAULTS = {
  book: BOOK,
  vault: VAULT,
  feeUstx: BigInt(process.env.FEE_USTX || 30000),
  minClaimUstx: BigInt(process.env.MIN_CLAIM_USTX || 1000000),
  clear: process.env.NO_CLEAR !== '1',
};
const BATCH = 50;

// Every owner that ever deposited, from the book's print events.
export async function hiroSellers(reader, book = BOOK) {
  const owners = new Set();
  for (let offset = 0; ; offset += 50) {
    const page = await reader.get(`/extended/v1/contract/${book}/events?limit=50&offset=${offset}`);
    for (const e of page.results || []) {
      const hex = e.contract_log?.value?.hex;
      if (!hex) continue;
      const v = cvToJSON(hexToCV(hex)).value;
      if (v?.notification?.value === 'deposit') owners.add(v.payload.value.owner.value);
    }
    if (!page.results || page.results.length < 50) break;
  }
  return [...owners];
}

// `sellers` is the list of owners to look at.
export async function plan(reader, caller, sellers, cfg = DEFAULTS) {
  const s = { ...(await readBook(reader, cfg.book)), burn: await reader.burnHeight() };
  const out = { state: s, calls: [], notes: [], claims: [] };
  if (cfg.clear && !s.paused && s.epoch > 0n && s.burn >= s.closesAt) {
    const vault = await reader.stx(cfg.vault);
    const budget = u(j(await reader.ro(cfg.vault, 'get-config', [])).value['pyth-fee-budget']);
    out.notes.push(`epoch ${s.epoch} closed at ${s.closesAt}: clear first`);
    if (vault > budget) out.calls.push({ label: 'fuel-fair-book', contract: cfg.vault, fn: 'fuel-fair-book', args: [], ...noOutflow(caller) });
    out.calls.push({ label: 'clear', contract: cfg.book, fn: 'clear', args: [], ...noOutflow(caller) });
    return out;
  }
  for (const who of sellers) {
    const pos = await readPosition(reader, who, cfg.book);
    if (pos && (pos.ustx >= cfg.minClaimUstx || pos.fillsLeft > 0n)) out.claims.push({ owner: who, ustx: pos.ustx });
  }
  const total = out.claims.reduce((x, c) => x + c.ustx, 0n);
  out.notes.push(`${sellers.length} sellers; ${out.claims.length} with ${fmt(cfg.minClaimUstx)} STX or more (or over 50 fills) to claim, ${fmt(total)} STX in all`);
  for (let i = 0; i < out.claims.length; i += BATCH) {
    const batch = out.claims.slice(i, i + BATCH);
    out.calls.push({ label: `claim-many ${i / BATCH + 1} (${batch.length})`, contract: cfg.book, fn: 'claim-many',
      args: [Cl.list(batch.map((c) => Cl.principal(c.owner)))], ...noOutflow(caller) });
  }
  return out;
}

// Rounds until maxRounds; `sellers()` is re-read every round (new deposits).
export async function runRounds({ reader, caller, sellers, cfg = DEFAULTS, execute, idle, log = console.log, maxRounds = Infinity }) {
  const rounds = [];
  let failed = 0;
  for (let n = 1; n <= maxRounds; n++) {
    const p = await plan(reader, caller, await sellers(), cfg);
    log(`round ${n}: epoch ${p.state.epoch}, closes at ${p.state.closesAt} (now ${p.state.burn})`);
    for (const note of p.notes) log(`  ${note}`);
    if (!p.calls.length) { if (await idle(p) === false) return { rounds, stop: 'idle' }; continue; }
    rounds.push(p);
    if (await execute(p.calls, p)) failed = 0;
    else if (++failed >= 3) { log('  three failed rounds in a row: stopping'); return { rounds, stop: 'failing' }; }
  }
  return { rounds, stop: 'max-rounds' };
}

async function main(argv) {
  requireContracts();
  const key = process.env.STACKS_PRIVATE_KEY;
  const caller = key ? getAddressFromPrivateKey(key, 'mainnet') : process.env.BOT_ADDRESS || DEFAULTS.book.split('.')[0];
  const reader = hiroReader();
  const sellers = () => hiroSellers(reader, DEFAULTS.book);
  if (!argv.includes('--broadcast')) {
    const p = await plan(reader, caller, await sellers());
    for (const n of p.notes) console.log(`  ${n}`);
    for (const c of p.claims) console.log(`  ${c.owner}: ${fmt(c.ustx)} STX`);
    for (const c of p.calls) console.log(`  -> ${c.contract}.${c.fn} (${c.label})`);
    console.log('  dry run: add --broadcast to send');
    return;
  }
  if (!key) throw new Error('--broadcast needs STACKS_PRIVATE_KEY');
  const poll = Number(process.env.POLL_SECS || 300) * 1000;
  const r = await runRounds({ reader, caller, sellers, execute: (calls) => send(calls, key, DEFAULTS.feeUstx, reader.api), idle: () => sleep(poll) });
  console.log(`stopped (${r.stop}) after ${r.rounds.length} rounds`);
}

if (import.meta.url === `file://${process.argv[1]}`) {
  try { await main(process.argv.slice(2)); } catch (e) { console.error(e.message); process.exitCode = 1; }
}
