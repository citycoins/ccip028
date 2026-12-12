import { Cl } from '@stacks/transactions';
import { makeSim, NODE, MIA, X, Y, Z, BOOK, PROPOSAL, R, ONE, M, uint, field, ask } from './_mia-rung-setup.mjs';

const s = makeSim('mia-rung-rescale4');

async function main() {
  const extra = (await (await fetch(`${NODE}/extended/v1/tokens/ft/${MIA}::miamicoin/holders?limit=50`)).json()).results
    .filter(function h(x) { return BigInt(x.balance) >= 2000000n * M && !x.address.includes('.') && ![X, Y, Z].includes(x.address); })
    .map(function a(x) { return x.address; });
  const members = [X, Y, Z, extra[0], extra[1]];
  await s.setup();
  await s.initAll();
  await s.executeVia(PROPOSAL);
  const par = uint(await s.read(BOOK, '(get-par-scaled)'));
  await s.advance(1008);
  const r = R[1000];
  const xs = await s.stx(X), xm = await s.mia(X);
  let fills = [];
  for (let i = 0; i < 5; i++) {
    await s.call(`member ${i} deposits 1M`, members[i], r, 'deposit', [Cl.uint(ONE)]);
    if (i === 4) break;
    const total = field(await s.offer(r), 'amount');
    const keep = total / 2000n;
    const f = ask(total, par, 1000) - ask(keep, par, 1000);
    fills.push({ total, f });
    await s.fill(`fill ${i + 1}: leave ~0.05%`, f);
    await s.call(`sync ${i + 1}`, Z, r, 'sync');
    s.check(`scale after fill ${i + 1}`, await s.read(r, '(get-state)'), function v(x) { return x.includes(`(scale u${i + 1})`); });
  }
  await s.call('X (inactive through 4 rescales) claims', X, r, 'claim');
  await s.call('X withdraws', X, r, 'withdraw', [Cl.uint(10000000n * M)], function v(x) { return x.startsWith('(ok') || x === '(err u7006)'; });
  const got = (await s.stx(X)) - xs, back = (await s.mia(X)) - xm;
  const exact = fills.reduce(function a(acc, x, i) { return acc + x.f * (i === 0 ? 1n : 1n) / (i === 0 ? 1n : 2000n ** BigInt(i)); }, 0n);
  s.check('X keeps the full first fill', got >= fills[0].f, true);
  s.check('X loss vs exact share under 1 STX', exact - got < 1000000n, true);
  s.check('X MIA back is dust (under 1 MIA)', back < M, true);
  for (let i = 1; i < 5; i++) {
    await s.call(`member ${i} withdraws`, members[i], r, 'withdraw', [Cl.uint(10000000n * M)], function v(x) { return x.startsWith('(ok') || x === '(err u7006)'; });
  }
  s.check('rung MIA left is dust', await s.mia(r), function z(v) { return v < M; });
  s.done();
}
main().catch(s.fail);
