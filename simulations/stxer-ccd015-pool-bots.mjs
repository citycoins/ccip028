// stxer-ccd015-pool-bots.mjs: bots/redeem-arb.mjs and bots/claim-bot.mjs on a
// mainnet fork, against the pool book after CCIP-028 activates (three real
// approver signals). Both bots plan with their own code over the fork and
// send their own transactions with their own post-conditions.
//
// Fixtures: a real STX holder sends FUND_STX (default 3,000) to the vault,
// standing in for sBTC proceeds; a real MIA holder (SELLER) deposits 500,000
// MIA into pool 5 (95% of par). The arbitrage bot is a real STX holder that
// ALEX does not blocklist.
//   1. Before the freeze the arbitrage bot waits.
//   2. In the freeze it buys MIA on ALEX and deposits it where it is paid
//      the most, and fuels the book from the vault. With 3,000 STX in the
//      book that is pool 6: one step under the rival, so the clear fills the
//      bot first and the budget runs out before pool 5 (joining the rival at
//      par would pay more per MIA but fit less MIA).
//   3. At the close the claim bot clears, then claims for the sellers with
//      STX to collect (the bot); the rival keeps its MIA in pool 5 for the
//      next week. The arbitrage bot's STX gain is what it planned.
//   4. Afterwards neither bot has anything to do.
// Run from the repo root: node simulations/stxer-ccd015-pool-bots.mjs
import { harness, Cl, DEP, BOOK, VAULT, MIA, CALLER, SELLER, STX_HOLDER, STX_SEND } from './_ccip028-fork.mjs';
import { plan as arbPlan, DEFAULTS as ARB } from '../bots/redeem-arb.mjs';
import { plan as claimPlan, DEFAULTS as CLAIM } from '../bots/claim-bot.mjs';
import { readPosition, poolPrice, fmt, PAR_SCALE } from '../bots/_chain.mjs';

const h = harness(process.env.SIM_RESULTS_DIR || 'simulations/results/ccd015-pool-bots');
const BOT = process.env.BOT || 'SP1MGH8BH1KRY49Z7EE5TY0JVKT6C3NT9RTVM8FND';
const FUND = BigInt(Number(process.env.FUND_STX || 3000) * 1e6);
const arbCfg = { ...ARB, book: BOOK, vault: VAULT }, claimCfg = { ...CLAIM, book: BOOK, vault: VAULT };
const RIVAL = 500000n * 1000000n;
const big = (o) => o && Object.fromEntries(Object.entries(o).map(([k, v]) => [k, typeof v === 'bigint' ? String(v) : v]));

async function main() {
  await h.setup({ offset: 50, extra: [STX_SEND] });
  h.report.fixtures.push(`${BOT} (real STX holder) runs redeem-arb; ${CALLER} runs claim-bot; ${STX_HOLDER} sends ${fmt(FUND)} STX to the vault.`);
  h.report.fixtures.push(`${SELLER} (real MIA holder) deposits 500,000 MIA into pool 5 (95% of par).`);
  const arbReader = h.reader(BOT), claimReader = h.reader(CALLER);
  await h.call('fixture: STX to the vault', STX_HOLDER, `${DEP}.${STX_SEND[0]}`, 'send', [Cl.uint(FUND), Cl.principal(VAULT)]);
  await h.call('fixture: rival deposits 500,000 MIA into pool 5', SELLER, BOOK, 'deposit', [Cl.uint(5), Cl.uint(RIVAL)]);
  h.report.rounds = [];
  const log = (name, p) => { for (const n of p.notes) console.log(`  ${name}: ${n}`); h.report.rounds.push({ bot: name, notes: p.notes, calls: p.calls.map((c) => c.label), best: big(p.best) }); h.save(); };

  // 1. the open window: the arbitrage bot waits for the freeze
  let p = await arbPlan(arbReader, BOT, arbCfg); log('arb', p);
  h.check('arb: waits before the freeze', p.calls.length, 0);

  // 2. the freeze: buy on ALEX, deposit, fuel
  await h.toClose('freeze', 144n);
  p = await arbPlan(arbReader, BOT, arbCfg); log('arb', p);
  h.check('arb: swap, deposit and fuel', p.calls.map((c) => c.label).join(', '), 'alex swap STX->MIA, deposit, fuel-fair-book');
  const best = p.best, bot0 = await h.stx('bot STX before', BOT);
  h.check('arb: the planned gain is positive', best.gain > 0n, true);
  await h.send('arb round', BOT, p.calls);
  const pos = await readPosition(arbReader, BOT, BOOK);
  h.check(`arb: its MIA sits in pool ${best.k}`, `${pos.pool} ${pos.mia}`, `${best.k} ${best.amount}`);
  p = await arbPlan(arbReader, BOT, arbCfg); log('arb', p);
  h.check('arb: then waits for the clear', p.calls.length, 0);

  // 3. the close: the claim bot clears, then claims for both sellers
  await h.toClose('close');
  const sellers = [SELLER, BOT];
  let c = await claimPlan(claimReader, CALLER, sellers, claimCfg); log('claim', c);
  h.check('claim bot: clears first', c.calls.map((x) => x.label).join(', '), 'clear');
  const supply0 = h.uint(await h.read('MIA supply before', MIA, '(get-total-supply)'));
  await h.send('claim bot', CALLER, c.calls);
  const par = h.uint(await h.read('par-scaled', BOOK, '(get-par-scaled)'));
  h.check('the bot undercut the rival by one pool', best.level, 6);
  await h.read('only the bot sold, sent to the developer-pay contract (under 20M MIA)', BOOK, '(get total-to-dev-mia (get-info))', `u${best.amount}`);
  h.check('nothing is burned: the real supply does not change', h.uint(await h.read('MIA supply after', MIA, '(get-total-supply)')).toString(), supply0.toString());
  await h.read('the rival keeps its MIA in pool 5, nothing to claim', BOOK, `(get-position '${SELLER})`, `(some (tuple (fills-left u0) (mia u${RIVAL}) (pool u5) (ustx u0)))`);
  c = await claimPlan(claimReader, CALLER, sellers, claimCfg); log('claim', c);
  h.check('claim bot: one claim-many for the one seller with STX', c.calls.map((x) => x.label).join(', '), 'claim-many 1 (1)');
  const caller0 = await h.stx('claim bot STX before', CALLER);
  await h.send('claim bot', CALLER, c.calls);
  const gain = (await h.stx('bot STX after', BOT)) - bot0;
  h.report.result = { gainUstx: String(gain), plannedGainUstx: String(best.gain), clearingPool: best.level };
  h.check('arb: STX gain = the planned gain (within 10 micro-STX)', (best.gain - gain).toString(), (v) => BigInt(v) >= 0n && BigInt(v) <= 10n);
  h.check('claim bot pays no STX but fees', (await h.stx('claim bot STX after', CALLER)).toString(), caller0.toString());

  // 4. nothing left to do
  p = await arbPlan(arbReader, BOT, arbCfg); log('arb', p);
  h.check('arb: waits for the next freeze', p.calls.length, 0);
  c = await claimPlan(claimReader, CALLER, sellers, claimCfg); log('claim', c);
  h.check('claim bot: nothing to claim', c.calls.length, 0);
  h.done();
}
main().catch(h.fail);
