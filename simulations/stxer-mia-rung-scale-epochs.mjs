import { Cl } from '@stacks/transactions';
import { makeSim, NODE, MIA, X, Y, Z, FUNDER, SEND, BOOK, PROPOSAL, R, M, ONE, uint, field } from './_mia-rung-setup.mjs';

// One rung (10%) through 3 rescales and 2 round changes, 7 members.
// Every member's MIA and STX is checked against an exact pro-rata model.
//
// Round 0: A 4M + B 2M -> fill 1 (half) -> C joins 1M -> B withdraws 500k
//   -> fill 2 leaves 2k MIA (index < 1e9: scale 1) -> D joins 2M
//   -> fill 3 leaves 1.5k (scale 2) -> B, C claim (stored at scale 0)
//   -> D withdraws 300 MIA -> E joins 1M -> fill 4 leaves 800 (scale 3)
//   -> F joins 1M -> fill 5 leaves 0.5 MIA (index < 1e6: round 0 closes)
// Round 1: C, D, E, F claim round 0; B deposits 1M (settles round 0); G joins 1M
//   -> fill 6 (half) -> B withdraws 200k -> fill 7 (half)
//   -> B, G withdraw all (last member out: round 1 closes)
// A (scale 0, 3 rescales) claims round 0 last and takes the reserve rest.

const s = makeSim('mia-rung-scale-epochs');
const P = 10n ** 24n; // model precision
const TOL = BigInt(process.env.TOL || 10); // µ tolerance per member
const r = R[1000];
const ALL = 10000000n * M;

const mdl = {};
let cur = [];
let spentTotal = 0n;

function member(name, addr) { mdl[name] = { name, addr, mia: 0n, earned: 0n, sold: 0n, paid: 0n, back: 0n, dep: 0n, wdr: 0n }; }
function sum(names, k) { return names.reduce(function a(acc, n) { return acc + mdl[n][k]; }, 0n); }
function nearP(scaled, tol = TOL) { return function n(v) { const d = BigInt(v) * P - scaled; return d <= tol * P && d >= -tol * P; }; }
function dev(v, scaled) { return Number(BigInt(v) * P - scaled) / Number(P); }
async function state() { return s.read(r, '(get-state)'); }

async function checkPaid(name, stxPaid, miaPaid, closed) {
  const m = mdl[name];
  m.paid += stxPaid;
  s.check(`${name} cumulative STX ${m.paid} vs model (dev ${dev(m.paid, m.earned)})`, m.paid, nearP(m.earned));
  if (closed) {
    m.back += miaPaid;
    s.check(`${name} MIA back ${miaPaid} vs model (dev ${dev(miaPaid, m.mia)})`, miaPaid, nearP(m.mia));
    m.mia = 0n;
  } else s.check(`${name} no MIA paid in its own round`, miaPaid, 0n);
}

async function deposit(name, amount, expectEpoch) {
  const m = mdl[name];
  const closed = m.mia > 0n && !cur.includes(name);
  const v = await s.call(`${name} deposits ${amount / M} MIA`, m.addr, r, 'deposit', [Cl.uint(amount)],
    function e(x) { return x.startsWith('(ok') && x.includes(`(epoch u${expectEpoch})`); });
  await checkPaid(name, field(v, 'stx-paid'), field(v, 'mia-paid'), closed);
  m.mia += amount * P; m.dep += amount;
  if (!cur.includes(name)) cur.push(name);
}

async function withdraw(name, amount) {
  const m = mdl[name];
  const v = await s.call(`${name} withdraws ${amount === ALL ? 'all' : `${amount / M} MIA`}`, m.addr, r, 'withdraw', [Cl.uint(amount)]);
  const took = field(v, 'mia');
  await checkPaid(name, field(v, 'stx'), 0n, false);
  m.wdr += took;
  if (amount === ALL) {
    s.check(`${name} full withdraw MIA ${took} vs model (dev ${dev(took, m.mia)})`, took, nearP(m.mia));
    m.back += took; m.mia = 0n; cur = cur.filter(function f(n) { return n !== name; });
  } else {
    s.check(`${name} partial withdraw exact`, took, amount);
    m.back += took; m.mia -= amount * P;
  }
}

async function claim(name) {
  const m = mdl[name];
  const closed = !cur.includes(name);
  const v = await s.call(`${name} claims${closed ? ' the closed round' : ''}`, m.addr, r, 'claim');
  await checkPaid(name, field(v, 'stx'), field(v, 'mia'), closed);
}

async function fill(label, leave) {
  const o = await s.offer(r);
  const Q = field(o, 'amount'), K = field(o, 'ustx');
  s.check(`${label}: book holds no STX before`, await s.stx(BOOK), 0n);
  const before = sum(cur, 'mia');
  s.check(`${label}: offer ${Q} = model round MIA`, Q, nearP(before, 50n));
  const S = leave === 0n ? K : K - K * leave / Q;
  await s.call(`${label}: ${S} uSTX lands in the book`, FUNDER, SEND, 'send', [Cl.uint(S), Cl.principal(BOOK)]);
  const v = await s.call(`${label}: cross`, X, BOOK, 'cross-book');
  const acquired = field(v, 'acquired'), spent = field(v, 'spent');
  s.check(`${label}: all STX spent on the rung`, spent, S);
  await s.advance(2);
  spentTotal += spent;
  // pro-rata on the model, by each member's MIA before the fill
  for (const n of cur) {
    const m = mdl[n];
    const sold = m.mia * acquired * P / before;
    m.earned += m.mia * spent * P / before;
    m.sold += sold; m.mia -= sold;
  }
  console.log(`  ${label}: Q=${Q} K=${K} S=${S} acquired=${acquired} left=${Q - acquired}`);
  return { Q, acquired, spent };
}

async function main() {
  const holders = (await (await fetch(`${NODE}/extended/v1/tokens/ft/${MIA}::miamicoin/holders?limit=50`)).json()).results
    .filter(function h(x) { return BigInt(x.balance) >= 4000000n * M && !x.address.includes('.') && ![X, Y, Z, FUNDER].includes(x.address); })
    .map(function a(x) { return x.address; });
  const addrs = [X, Y, Z, ...holders];
  ['A', 'B', 'C', 'D', 'E', 'F', 'G'].forEach(function m(n, i) { member(n, addrs[i]); });
  await s.setup();
  await s.initAll();
  await s.executeVia(PROPOSAL);
  await s.advance(1008);
  s.check('rung starts empty', `${await s.mia(r)}/${await s.stx(r)}`, '0/0');
  for (const n of Object.keys(mdl)) { mdl[n].m0 = await s.mia(mdl[n].addr); mdl[n].s0 = await s.stx(mdl[n].addr); }

  // ---- round 0 ----
  await deposit('A', 4n * ONE, 0);
  await deposit('B', 2n * ONE, 0);
  await fill('fill 1 (half)', 3n * ONE);
  await deposit('C', ONE, 0);
  await withdraw('B', 500000n * M);
  await fill('fill 2 (leave 2k)', 2000n * M);
  s.check('leftover refunded: no offer', await s.offer(r), 'none');
  await s.call('sync after fill 2', Z, r, 'sync');
  s.check('scale 1, epoch 0', await state(), function v(x) { return x.includes('(scale u1)') && x.includes('(epoch u0)'); });
  await deposit('D', 2n * ONE, 0);
  await fill('fill 3 (leave 1.5k)', 1500n * M);
  await s.call('sync after fill 3', Z, r, 'sync');
  s.check('scale 2, epoch 0', await state(), function v(x) { return x.includes('(scale u2)') && x.includes('(epoch u0)'); });
  await claim('B');
  await claim('C');
  await withdraw('D', 300n * M);
  await deposit('E', ONE, 0);
  await fill('fill 4 (leave 800)', 800n * M);
  await s.call('sync after fill 4', Z, r, 'sync');
  s.check('scale 3, epoch 0', await state(), function v(x) { return x.includes('(scale u3)') && x.includes('(epoch u0)'); });
  await deposit('F', ONE, 0);
  await fill('fill 5 (leave 0.5 MIA)', M / 2n);
  await s.call('sync after fill 5', Z, r, 'sync');
  s.check('round 0 closed: epoch 1, scale 3', await state(), function v(x) { return x.includes('(scale u3)') && x.includes('(epoch u1)') && x.includes('(members u0)'); });
  const res0 = await s.read(r, '(map-get? epoch-reserve u0)');
  s.check('round 0 reserve: 6 members left', res0, function v(x) { return x.includes('(left u6)'); });
  const closed0 = cur; cur = [];
  s.check('round 0 reserve MIA = model', field(res0, 'reserve'), nearP(sum(closed0, 'mia'), 2n));
  s.check('round 0 reserve STX = model unpaid', field(res0, 'proceeds'), nearP(sum(closed0, 'earned') - sum(closed0, 'paid') * P, 6n));

  // ---- round 1 ----
  for (const n of ['C', 'D', 'E', 'F']) await claim(n);
  await deposit('B', ONE, 1);
  await deposit('G', ONE, 1);
  await fill('fill 6 (half)', ONE);
  await withdraw('B', 200000n * M);
  await fill('fill 7 (half)', 400000n * M);
  await withdraw('B', ALL);
  await withdraw('G', ALL);
  s.check('round 1 closed by last member out: epoch 2', await state(), function v(x) { return x.includes('(epoch u2)') && x.includes('(members u0)'); });

  // A: joined at scale 0, back after 3 rescales and 2 round changes, last claimer of round 0
  await claim('A');
  s.check('round 0 reserve fully claimed', await s.read(r, '(map-get? epoch-reserve u0)'), 'none');

  // ---- totals ----
  let paidAll = 0n;
  for (const n of Object.keys(mdl)) {
    const m = mdl[n];
    const dm = (await s.mia(m.addr)) - m.m0, ds = (await s.stx(m.addr)) - m.s0;
    s.check(`${n} STX delta ${ds} = model ${m.earned / P} (dev ${dev(ds, m.earned)})`, ds, nearP(m.earned));
    s.check(`${n} MIA delta ${dm} = -sold ${-m.sold / P} (dev ${dev(-dm, m.sold)})`, -dm, nearP(m.sold));
    s.check(`${n} has no position`, await s.read(r, `(get-position '${m.addr})`), function z(x) { return ['mia', 'shares', 'stx'].every(function k(f) { return field(x, f) === 0n; }); });
    paidAll += ds;
  }
  const rs = await s.stx(r), rm = await s.mia(r);
  s.check(`sum of payouts ${paidAll} + rung STX ${rs} = STX in ${spentTotal}`, paidAll + rs, spentTotal);
  s.check('rung STX dust', rs, function z(v) { return v <= 10n; });
  s.check('rung MIA dust', rm, function z(v) { return v <= 10n; });
  s.check('book holds no STX', await s.stx(BOOK), 0n);
  s.check('final state', await state(), function v(x) { return x.includes('(total-shares u0)') && x.includes('(held-mia u0)') && x.includes('(resting u0)'); });
  s.done();
}
main().catch(s.fail);
