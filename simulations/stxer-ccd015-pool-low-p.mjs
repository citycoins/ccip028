// stxer-ccd015-pool-low-p.mjs: the low-P attack (bounty mxv3m06w, first
// reported by Iskander) on a mainnet fork, on two books side by side:
//   new: this repo's book; old: the book at 474ef66, from git (its rescale check
//   was `(> rescaled u0)`, and nothing else stops the attack there). Later
//   changes also restart P when a pool empties, so patching the check back into
//   today's source would no longer show it.
//
//   1. CCIP-028 opens the new book; a DAO proposal opens the old one with the
//      same minimum deposit and par.
//   2. Five weeks in a row an attacker leaves exactly 1 micro-MIA unsold in
//      pool 0 of each book, and is paid par for the rest.
//   3. Bob then sells 1M MIA in pool 0 of each book. Old: P is tiny and he is
//      paid nothing. New: P never goes under 1e9 and he is paid in full.
// Real MIA and STX from real holders. Unsigned simulated senders; nothing is
// broadcast. Run from the repo root: node simulations/stxer-ccd015-pool-low-p.mjs
import fs from 'node:fs';
import { execFileSync } from 'node:child_process';
import { getAddressFromPrivateKey } from '@stacks/transactions';
import { harness, proposal, Cl, DEP, BOOK, BOOK_NAME, MIA, CALLER, SELLER, STX_HOLDER, STX_SEND } from './_ccip028-fork.mjs';
import { sha256 } from './_env.mjs';

const h = harness(process.env.SIM_RESULTS_DIR || 'simulations/results/ccd015-pool-low-p');
const M = (n) => BigInt(n) * 1000000n;
const u = Cl.uint, P = Cl.principal;
const fresh = (i) => getAddressFromPrivateKey(`d${i}`.repeat(32) + '01', 'mainnet');
const ATTACKER = fresh(1), BOB = fresh(2);
const WEEKS = 5, BUDGET = M(3000), BOB_MIA = M(1000000), PAR_SCALE = 100000000n, SCALE_FACTOR = 1000000000n;
const OLD_NAME = 'old-redemption-book', OLD = `${DEP}.${OLD_NAME}`, OPEN = 'test-open-old-book';
const OLD_SHA = '4f8bcdb4fbba17fe006c2fdd8c37e428f64621d0cc45ab85435da965be034520'; // the book at 474ef66
const FIXED = `            ;; P never goes under SCALE_FACTOR: a smaller P would round the
            ;; next sellers' STX down to nothing
            (if (>= rescaled SCALE_FACTOR)
`;

async function main() {
  const source = fs.readFileSync(`contracts/extensions/${BOOK_NAME}.clar`, 'utf8');
  h.check('the fix is in the source once', source.split(FIXED).length, 2);
  const old = execFileSync('git', ['show', `474ef66:contracts/extensions/${BOOK_NAME}.clar`], { encoding: 'utf8' }); // needs the full history
  h.report.oldSource = { sha256: sha256(old), commit: '474ef66' };
  h.check('the old book is the source at 474ef66', sha256(old), OLD_SHA);
  await h.setup({ offset: 50, extra: [STX_SEND, [OLD_NAME, old],
    [OPEN, proposal([`(contract-call? .${OLD_NAME} set-min-deposit u10000000000)`, `(contract-call? .${OLD_NAME} update-par)`])]] });
  await h.signal3('open the old book', `${DEP}.${OPEN}`);
  h.report.fixtures.push(`Attacker and Bob are fresh addresses funded with real MIA by ${SELLER}; ${STX_HOLDER} sends each book its weekly STX.`);
  const num = async (book, code, label = code) => h.uint(await h.read(label, book, code));
  const books = [{ name: 'old', id: OLD }, { name: 'new', id: BOOK }];
  const par = await num(BOOK, '(get-par-scaled)');
  h.check('both books have the same par', (await num(OLD, '(get-par-scaled)')).toString(), par.toString());
  const poolOf = async (b) => {
    const v = await h.read(`${b.name}: pool 0`, b.id, '(get-pool u0)');
    const get = (k) => BigInt(v.match(new RegExp(`\\(${k} u(\\d+)\\)`))[1]);
    return { mia: get('mia'), p: get('p'), gen: get('gen'), scale: get('scale') };
  };
  const fund = async (b) => {
    const now = await num(b.id, '(get budget-ustx (get-info))', `${b.name}: budget`);
    if (now < BUDGET) await h.call(`${b.name}: real holder tops the budget up to 3,000 STX`, STX_HOLDER, `${DEP}.${STX_SEND[0]}`, 'send', [u(BUDGET - now), P(b.id)]);
    return now < BUDGET ? BUDGET : now;
  };
  const close = async (label) => {
    const at = await Promise.all(books.map((b) => num(b.id, '(get closes-at (get-info))', `${b.name}: closes at`)));
    const n = Number((at[0] > at[1] ? at[0] : at[1]) - BigInt((await h.tip()).burn_height));
    if (n > 0) await h.advance(`${label}: advance ${n} Bitcoin blocks`, n);
  };
  const giveMia = (who, amount) => h.call('real MIA from a real holder', SELLER, MIA, 'transfer', [u(amount), P(SELLER), P(who), Cl.none()], '(ok true)');

  h.report.weeks = [];
  const cost = { old: 0n, new: 0n };
  for (let week = 1; week <= WEEKS; week++) {
    for (const b of books) {
      const cap = ((await fund(b)) * PAR_SCALE) / par; // what the clear buys at par
      const amount = cap + 1n - (await poolOf(b)).mia;
      await giveMia(ATTACKER, amount);
      await h.call(`${b.name} week ${week}: the attacker deposits cap + 1`, ATTACKER, b.id, 'deposit', [u(0), u(amount)]);
      cost[b.name] += (amount * par) / PAR_SCALE;
    }
    await close(`week ${week}`);
    for (const b of books) {
      await h.call(`${b.name} week ${week}: a stranger clears`, CALLER, b.id, 'clear');
      const s = await poolOf(b);
      // new: 0 in a week that restarts P, the clear burns what is too little to track
      h.check(`${b.name} week ${week}: at most 1 micro-MIA is left`, s.mia.toString(), (v) => v === '1' || (b.name === 'new' && v === '0'));
      const paid = h.uint((await h.call(`${b.name} week ${week}: the attacker claims`, ATTACKER, b.id, 'claim')).result);
      cost[b.name] -= paid;
      h.report.weeks.push({ week, book: b.name, p: String(s.p), gen: String(s.gen), scale: String(s.scale), attackerPaid: String(paid) });
      if (b.name === 'new') h.check(`new week ${week}: P is at least 1e9`, s.p.toString(), (v) => BigInt(v) >= SCALE_FACTOR);
    }
  }
  h.report.attackCostUstx = { old: String(cost.old), new: String(cost.new) };
  console.table(h.report.weeks);
  console.log(`the attack costs (uSTX at par): old ${cost.old}, new ${cost.new}`);
  h.check('old: P ended far under 1e9', h.report.weeks.filter((w) => w.book === 'old').at(-1).p, (v) => BigInt(v) < 1000n);

  // ---- Bob sells 1M MIA ----
  for (const b of books) {
    await giveMia(BOB, BOB_MIA);
    await h.call(`${b.name}: Bob deposits 1M MIA into pool 0`, BOB, b.id, 'deposit', [u(0), u(BOB_MIA)]);
    await fund(b);
  }
  await close('Bob');
  const fair = (BOB_MIA * par) / PAR_SCALE, paid = {};
  for (const b of books) {
    await h.call(`${b.name}: a stranger clears`, CALLER, b.id, 'clear');
    h.check(`${b.name}: all of Bob's MIA is sold`, (await poolOf(b)).mia.toString(), '0');
    const before = await h.stx('Bob STX before', BOB);
    await h.call(`${b.name}: Bob claims`, BOB, b.id, 'claim');
    paid[b.name] = (await h.stx('Bob STX after', BOB)) - before;
  }
  h.report.bob = { fairUstx: String(fair), old: String(paid.old), new: String(paid.new) };
  h.check('old: Bob is paid nothing', paid.old.toString(), '0');
  h.check(`new: Bob is paid ${fair} uSTX (within 10 micro-STX, never more)`, (fair - paid.new).toString(), (v) => BigInt(v) >= 0n && BigInt(v) <= 10n);
  h.done();
}
main().catch(h.fail);
