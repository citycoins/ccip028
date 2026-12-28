// redeem-arb.mjs: buy MIA on ALEX with STX and sell it in the ccd015 pool
// book's weekly auction (SPEC-ccd015-pool-book.md).
//
//   node bots/redeem-arb.mjs                dry run: print the next round, send nothing
//   node bots/redeem-arb.mjs --broadcast    run round after round
//   node bots/redeem-arb.mjs --withdraw --broadcast   take unsold MIA back (not in the freeze)
//
// Each round does the first of these that applies:
//   1. the epoch has closed: fuel-fair-book (if the vault holds STX) and clear;
//   2. the bot has STX to claim: claim;
//   3. the bot has unsold MIA in a pool: wait for the clear;
//   4. otherwise, in the freeze (the last day before the close; DEPOSIT_ANYTIME=1
//      for any time): buy MIA on ALEX and deposit it into the pool that pays
//      the most, if the profit clears MIN_PROFIT_BPS after fees.
//
// Sizing and pool: the bot runs the book's clearing rule locally on the
// current pools and budget (book budget + vault STX waiting for fuel), with
// its own deposit added, for every pool and size. It only takes deposits
// that fill completely at the predicted price, and keeps the pool and size
// with the largest payout - STX spent. Everyone filled is paid the clearing
// pool's price, so a deposit that would itself become the clearing pool (and
// lower the price) scores lower than one that stays cheaper than it.
// Deposits made after the bot's (allowed until the close) can lower the
// price or the fill; depositing in the freeze leaves the least time for that.
//
// Env: STACKS_PRIVATE_KEY (for --broadcast), or BOT_ADDRESS for a dry run.
// BUDGET_STX per round (5000), MIN_PROFIT_BPS (300), SLIPPAGE_BPS (100),
// FEE_USTX per transaction (30000), DEPOSIT_ANYTIME, POLL_SECS (60),
// DEPLOYER / BOOK / VAULT, STACKS_API_URL.
import { Cl, Pc, PostConditionMode, getAddressFromPrivateKey } from '@stacks/transactions';
import { BOOK, VAULT, MIA, MAX_PER_TRANSACTION, PAR_SCALE, POOL_COUNT, j, u, min, fmt, sleep,
  hiroReader, requireContracts, readBook, readPosition, clearLocal, noOutflow, send } from './_chain.mjs';

export { fmt };
export const ALEX = 'SP102V8P0F7JX67ARQ77WEA3D3CFB5XW39REDT0AM';
export const ALEX_POOL = `${ALEX}.amm-pool-v2-01`, ALEX_VAULT = `${ALEX}.amm-vault-v2-01`;
export const WSTX = `${ALEX}.token-wstx-v2`, WMIA = `${ALEX}.token-wmia`;
export const FACTOR = 100000000n; // the STX/MIA pool (pool-id 16)
export const DEFAULTS = {
  book: BOOK,
  vault: VAULT,
  budgetUstx: BigInt(Math.round(Number(process.env.BUDGET_STX || 5000) * 1e6)),
  minProfitBps: BigInt(process.env.MIN_PROFIT_BPS || 300),
  slippageBps: BigInt(process.env.SLIPPAGE_BPS || 100),
  feeUstx: BigInt(process.env.FEE_USTX || 30000),
  depositAnytime: process.env.DEPOSIT_ANYTIME === '1',
};
const ONE_8 = 100000000n;

// ALEX constant-product math (fixed point 1e8), for the search; the chosen
// size is re-quoted on-chain before it is used.
function quoteLocal(pool, dxUstx) {
  const dx0 = dxUstx * 100n;
  const dx = dx0 - (dx0 * pool.feeRateX + ONE_8 - 1n) / ONE_8;
  if (dx < pool.threshold) return null;
  const dy = (((dx * pool.y) / ONE_8) * ONE_8) / (pool.x + dx);
  if (dx >= (pool.x * pool.maxIn) / ONE_8 || dy >= (pool.y * pool.maxOut) / ONE_8) return null;
  return dy / 100n;
}

async function quoteMia(reader, pool, dxUstx) {
  const dx = dxUstx * 100n;
  const fee = (dx * pool.feeRateX + ONE_8 - 1n) / ONE_8;
  const r = j(await reader.ro(ALEX_POOL, 'get-helper', [Cl.principal(WSTX), Cl.principal(WMIA), Cl.uint(FACTOR), Cl.uint(dx - fee)]));
  return r.success ? u(r.value) / 100n : null;
}

export async function readState(reader, bot, cfg = DEFAULTS) {
  const book = await readBook(reader, cfg.book);
  const vaultCfg = j(await reader.ro(cfg.vault, 'get-config', [])).value;
  const poolJ = j(await reader.ro(ALEX_POOL, 'get-pool-details', [Cl.principal(WSTX), Cl.principal(WMIA), Cl.uint(FACTOR)]));
  if (!poolJ.success) throw new Error('ALEX STX/MIA pool not found');
  const p = poolJ.value.value;
  return {
    ...book,
    burn: await reader.burnHeight(),
    position: await readPosition(reader, bot, cfg.book),
    vaultUstx: await reader.stx(cfg.vault), pythFeeBudget: u(vaultCfg['pyth-fee-budget']),
    pool: { x: u(p['balance-x']), y: u(p['balance-y']), feeRateX: u(p['fee-rate-x']), threshold: u(p['threshold-x']),
      maxIn: u(p['max-in-ratio']), maxOut: u(p['max-out-ratio']) },
    botUstx: await reader.stx(bot),
    blocklisted: j(await reader.ro(`${ALEX}.amm-registry-v2-01`, 'is-blocklisted-or-default', [Cl.principal(bot)])).value,
  };
}

// Payout of depositing `amount` into pool `k`: the predicted clear with it
// added; null unless all of it fills.
export function payoutAt(s, budget, k, amount) {
  const pools = s.pools.slice();
  pools[k] += amount;
  const r = clearLocal(pools, s.par, budget);
  if (r.level === null || r.fills[k] < pools[k]) return null;
  return { pay: (amount * r.price) / PAR_SCALE, level: r.level, price: r.price };
}

export async function plan(reader, bot, cfg = DEFAULTS, mode = {}) {
  const s = await readState(reader, bot, cfg);
  const fuel = s.vaultUstx > s.pythFeeBudget ? s.vaultUstx - s.pythFeeBudget : 0n;
  const budget = s.budget + fuel;
  const out = { state: s, calls: [], notes: [], budget };
  const fuelCall = fuel > 0n ? [{ label: 'fuel-fair-book', contract: cfg.vault, fn: 'fuel-fair-book', args: [], ...noOutflow(bot) }] : [];

  if (s.paused || s.par === 0n) { out.notes.push('book paused or par not set: nothing to do'); return out; }
  const pos = s.position;
  if (mode.withdraw) {
    if (!pos || pos.mia === 0n) out.notes.push('no unsold MIA to withdraw');
    else if (pos.fillsLeft > 0n) {
      out.notes.push(`${pos.fillsLeft} fills left after the next claim: claim, then withdraw`);
      out.calls.push({ label: 'claim', contract: cfg.book, fn: 'claim', args: [], ...noOutflow(bot) });
    }
    else if (s.frozen) out.notes.push('the book is in its freeze: no withdrawals until the clear');
    else out.calls.push({ label: 'withdraw', contract: cfg.book, fn: 'withdraw', args: [Cl.uint(pos.mia)], ...noOutflow(bot) });
    return out;
  }
  if (s.burn >= s.closesAt) {
    out.notes.push(`epoch ${s.epoch} closed at ${s.closesAt}: clear`);
    out.calls.push(...fuelCall, { label: 'clear', contract: cfg.book, fn: 'clear', args: [], ...noOutflow(bot) });
    return out;
  }
  if (pos && pos.ustx > 0n) {
    out.notes.push(`claim ${fmt(pos.ustx)} STX`);
    out.calls.push({ label: 'claim', contract: cfg.book, fn: 'claim', args: [], ...noOutflow(bot) });
    return out;
  }
  if (pos && pos.mia > 0n) {
    out.notes.push(`${fmt(pos.mia)} MIA waits in pool ${pos.pool} for the clear at ${s.closesAt}`);
    return out;
  }
  if (!cfg.depositAnytime && !s.frozen) {
    out.notes.push(`waiting for the freeze (from ${s.closesAt - 144n}) to deposit`);
    return out;
  }
  if (s.blocklisted) { out.notes.push('this address is on the ALEX blocklist: it cannot swap'); return out; }

  const cap = min(cfg.budgetUstx, s.botUstx > 5n * cfg.feeUstx ? s.botUstx - 5n * cfg.feeUstx : 0n);
  const floorOf = (dy) => (dy * (10000n - cfg.slippageBps)) / 10000n;
  const amountOf = (dx) => { const dy = dx > 0n ? quoteLocal(s.pool, dx) : 0n; return dy === null ? null : { dy, amount: floorOf(dy) }; };
  const evaluate = (k, dx) => {
    const a = amountOf(dx);
    if (!a || a.amount < s.minDeposit || a.amount > MAX_PER_TRANSACTION) return { dx, ok: false, gain: -1n << 200n };
    const r = payoutAt(s, budget, k, a.amount);
    if (!r) return { dx, ok: false, gain: -1n << 200n };
    return { dx, ok: true, k, ...a, ...r, gain: r.pay - dx };
  };
  let best = null;
  for (let k = POOL_COUNT - 1; k >= 0; k--) {
    // the largest dx that still fills completely in pool k
    let lo = 0n, hi = cap;
    if (evaluate(k, hi).ok) lo = hi;
    else for (let i = 0; i < 60 && hi - lo > 1000n; i++) { const mid = (lo + hi) / 2n; if (evaluate(k, mid).ok) lo = mid; else hi = mid; }
    if (lo === 0n) continue;
    // then the profit peak below it
    let a = 0n, b = lo;
    for (let i = 0; i < 80 && b - a > 1000n; i++) {
      const m1 = a + (b - a) * 382n / 1000n, m2 = a + (b - a) * 618n / 1000n;
      if (evaluate(k, m1).gain < evaluate(k, m2).gain) a = m1; else b = m2;
    }
    for (const c of [evaluate(k, b), evaluate(k, lo)]) if (c.ok && (!best || c.gain > best.gain)) best = c;
  }
  const preview = clearLocal(s.pools, s.par, budget);
  out.notes.push(`budget ${fmt(s.budget)} STX + vault ${fmt(fuel)} STX; without the bot the clear stops at pool ${preview.level ?? '-'}`);
  if (!best) { out.notes.push('no deposit fills completely'); return out; }

  // re-quote on-chain; a smaller result shrinks the deposit
  const dyChain = await quoteMia(reader, s.pool, best.dx);
  if (dyChain === null) { out.notes.push('the pool refused the quote'); return out; }
  if (dyChain < best.dy) {
    const r = payoutAt(s, budget, best.k, floorOf(dyChain));
    if (!r) { out.notes.push('the re-quoted size no longer fills'); return out; }
    best = { ...best, dy: dyChain, amount: floorOf(dyChain), ...r, gain: r.pay - best.dx };
  }
  if (best.amount < s.minDeposit) { out.notes.push(`size ${fmt(best.amount)} MIA is under the minimum ${fmt(s.minDeposit)}`); return out; }
  out.best = best;
  // swap, deposit, clear, claim (+ fuel)
  const fees = BigInt(4 + fuelCall.length) * cfg.feeUstx;
  if ((best.gain - fees) * 10000n < best.dx * cfg.minProfitBps) {
    out.notes.push(`profit ${fmt(best.gain - fees)} STX on ${fmt(best.dx)} STX is under ${cfg.minProfitBps} bps`);
    return out;
  }
  out.notes.push(`buy ~${fmt(best.dy)} MIA for ${fmt(best.dx)} STX, deposit ${fmt(best.amount)} MIA in pool ${best.k}; predicted clear at pool ${best.level} pays ${fmt(best.pay)} STX, profit ~${fmt(best.gain - fees)} STX after fees`);
  out.calls.push({
    label: 'alex swap STX->MIA', contract: ALEX_POOL, fn: 'swap-helper',
    args: [Cl.principal(WSTX), Cl.principal(WMIA), Cl.uint(FACTOR), Cl.uint(best.dx * 100n), Cl.some(Cl.uint(best.amount * 100n))],
    mode: PostConditionMode.Deny,
    pcs: [Pc.principal(bot).willSendEq(best.dx).ustx(), Pc.principal(ALEX_VAULT).willSendGte(best.amount).ft(MIA, 'miamicoin')],
  });
  out.calls.push({
    label: 'deposit', contract: cfg.book, fn: 'deposit', args: [Cl.uint(best.k), Cl.uint(best.amount)],
    mode: PostConditionMode.Deny, pcs: [Pc.principal(bot).willSendEq(best.amount).ft(MIA, 'miamicoin')],
  });
  out.calls.push(...fuelCall);
  return out;
}

// Rounds: a round that sends transactions waits for them (execute resolves
// once they confirmed); a round with nothing to do waits (idle). Three failed
// rounds in a row stop the bot.
export async function runRounds({ reader, bot, cfg = DEFAULTS, execute, idle, log = console.log, maxRounds = Infinity }) {
  const rounds = [];
  let failed = 0;
  for (let n = 1; n <= maxRounds; n++) {
    const p = await plan(reader, bot, cfg);
    const s = p.state;
    log(`round ${n}: epoch ${s.epoch} closes at ${s.closesAt} (now ${s.burn}${s.frozen ? ', frozen' : ''}); bot ${fmt(s.botUstx)} STX`);
    for (const note of p.notes) log(`  ${note}`);
    if (s.paused || s.par === 0n) return { rounds, stop: 'paused' };
    if (s.blocklisted && !p.calls.length) return { rounds, stop: 'blocklisted' };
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
  const bot = key ? getAddressFromPrivateKey(key, 'mainnet') : process.env.BOT_ADDRESS;
  if (!bot) throw new Error('set STACKS_PRIVATE_KEY (or BOT_ADDRESS for a dry run)');
  const reader = hiroReader();
  const broadcast = argv.includes('--broadcast');
  if (broadcast && !key) throw new Error('--broadcast needs STACKS_PRIVATE_KEY');
  if (argv.includes('--withdraw') || !broadcast) {
    const p = await plan(reader, bot, DEFAULTS, { withdraw: argv.includes('--withdraw') });
    for (const n of p.notes) console.log(`  ${n}`);
    for (const c of p.calls) console.log(`  -> ${c.contract}.${c.fn}`);
    if (!p.calls.length) return;
    if (!broadcast) { console.log('  dry run: add --broadcast to send'); return; }
    return send(p.calls, key, DEFAULTS.feeUstx, reader.api);
  }
  const poll = Number(process.env.POLL_SECS || 60) * 1000;
  const r = await runRounds({ reader, bot, execute: (calls) => send(calls, key, DEFAULTS.feeUstx, reader.api), idle: () => sleep(poll) });
  console.log(`stopped (${r.stop}) after ${r.rounds.length} rounds`);
}

if (import.meta.url === `file://${process.argv[1]}`) {
  try { await main(process.argv.slice(2)); } catch (e) { console.error(e.message); process.exitCode = 1; }
}
