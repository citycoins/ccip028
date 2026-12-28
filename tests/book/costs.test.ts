import { test } from 'vitest';
import { fileURLToPath } from 'node:url';
import { dirname, resolve } from 'node:path';
import assert from 'node:assert/strict';
import { initSimnet } from '@stacks/clarinet-sdk';
import { Cl, cvToString } from '@stacks/transactions';

// Execution cost of the pool book at its worst case: every pool non-empty and
// filled by one clear. The cost grows with the number of pools filled, not
// with the number of sellers. Limits are the epoch 4.x tenure budget
// (/v2/pox block_limit); the simulator's own receipt limit still has the
// older 15,000 reads. simulations/stxer-ccd015-pool-costs.mjs measures the
// same cases on a mainnet fork with real MIA.
const testDir = dirname(fileURLToPath(import.meta.url));
const bookManifest = resolve(testDir, '../.build/harness/Clarinet.toml');
const B = 'ccd015-redemption-book-mia-stx';
const PS = 100_000_000n;
const Q = 1_000_000_000n; // 1,000 MIA per pool
const u = Cl.uint;
const LIMIT = { runtime: 5_000_000_000, readCount: 30_000, readLength: 200_000_000, writeCount: 15_000, writeLength: 15_000_000 };
type Dim = keyof typeof LIMIT;

async function fiftyPools(q0 = Q, onePool?: number) {
  const sim = await initSimnet(bookManifest, true, { trackCosts: true, trackCoverage: false });
  const admin = sim.getAccounts().get('deployer')!;
  const alice = sim.getAccounts().get('wallet_1')!;
  const ok = (r: any) => { assert.equal(r.result.type, 'ok', cvToString(r.result)); return r; };
  const call = (fn: string, args: any[] = [], s = alice) => sim.callPublicFn(B, fn, args, s);
  const info = () => (sim.callReadOnlyFn(B, 'get-info', [], admin).result as any).value;
  ok(sim.callPublicFn('mock-base-dao', 'set-extension', [Cl.principal(admin), Cl.bool(true)], admin));
  ok(call('set-min-deposit', [u(10)], admin));
  ok(call('update-par', [], admin));
  const par = info()['par-scaled'].value as bigint;
  for (let i = 0; i < 50; i++) ok(sim.callPublicFn(`mock-book-seller-${i}`, 'deposit', [u(onePool ?? i), u(i === 0 ? q0 : Q)], admin));
  const close = () => sim.mineEmptyBurnBlocks(Number((info()['closes-at'].value as bigint) - BigInt(sim.burnBlockHeight)));
  const fund = (ustx: bigint) => ok(sim.transferSTX(ustx, `${admin}.${B}`, admin));
  const owners = Cl.list(Array.from({ length: 50 }, (_, i) => Cl.principal(`${admin}.mock-book-seller-${i}`)));
  return { sim, ok, call, par, close, fund, owners };
}

// the largest share of any tenure limit, in percent
function share(r: any) {
  const c = r.costs?.total;
  assert.ok(c, 'cost tracking is on');
  return Math.max(...(Object.keys(LIMIT) as Dim[]).map((k) => (100 * Number(c[k])) / LIMIT[k]));
}

test('pool book costs: a clear of all 50 pools and a claim-many of 50 stay under 2% of the tenure', async function () {
  // every pool sells out at par
  const w = await fiftyPools();
  w.fund((50n * Q * w.par) / PS + 1_000_000n);
  w.close();
  const full = w.ok(w.call('clear'));
  assert.equal(cvToString(full.result).includes(`(acquired u${50n * Q})`), true);
  assert.ok(share(full) < 2, `clear ${share(full)}%`);
  // each pool is read once, for both walks, and par once per walk
  assert.ok(full.costs.total.readCount < 200 && full.costs.total.writeCount < 120, `${full.costs.total.readCount} reads`);
  const claims = w.ok(w.call('claim-many', [w.owners]));
  assert.ok(share(claims) < 2, `claim-many ${share(claims)}%`);
  // owed-ustx is read and written once for the batch, not once per seller
  assert.ok(claims.costs.total.readCount < 315 && claims.costs.total.writeCount < 160);

  // 49 pools sell out, pool 0 down to 1 micro-MIA: a partial fill costs the same
  const v = await fiftyPools(100_000_000_000n);
  v.fund(((49n * Q + 100_000_000_000n - 1n) * v.par) / PS);
  v.close();
  const partial = v.ok(v.call('clear'));
  assert.ok(share(partial) < 2, `partial clear ${share(partial)}%`);
  assert.ok(partial.costs.total.readCount <= full.costs.total.readCount + 5);

  // nothing to buy: the walk over 50 pools alone
  const e = await fiftyPools();
  e.close();
  const empty = e.ok(e.call('clear'));
  assert.ok(share(empty) < 1, `empty clear ${share(empty)}%`);
});

// The market's source alone is over 90 KB, and a call reads all of it. Without a batch there
// is nothing to close, so the vault doesn't ask the market whether it is empty.
test('a clear that pulls in the vault\'s STX makes no market call while no batch is open', async function () {
  const w = await fiftyPools();
  w.ok(w.sim.transferSTX((20n * Q * w.par) / PS, `${w.sim.deployer}.ccd016-swap-vault-mia-v2`, w.sim.deployer));
  w.close();
  const cleared = w.ok(w.call('clear'));
  assert.ok((cleared.result as any).value.value.acquired.value > 0n);
  assert.ok(cleared.costs.total.readLength < 90_000, `${cleared.costs.total.readLength} bytes read`);
});

// A claim reads one record per fill the seller missed, at most 50 per call. The
// worst batch: 50 sellers of one pool, none of whom claimed for 50 weeks.
test('claim-many for 50 sellers who each missed 50 fills', async function () {
  const w = await fiftyPools(Q, 0);
  for (let week = 0; week < 50; week++) {
    w.fund((10n * Q * w.par) / PS / 25n);
    w.close();
    w.ok(w.call('clear'));
  }
  const claims = w.ok(w.call('claim-many', [w.owners]));
  assert.ok((claims.result as any).value.value > 0n);
  // 2,500 more reads than for sellers who missed one fill, or about 9% of the tenure
  assert.ok(claims.costs.total.readCount < 2_800, `${claims.costs.total.readCount} reads`);
  assert.ok(share(claims) < 10, `claim-many, 50 fills behind ${share(claims)}%`);
});
