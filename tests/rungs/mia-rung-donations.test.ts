// Port of simulations/stxer-mia-rung-donations.mjs.
import { test } from 'vitest';
import { Cl } from '@stacks/transactions';
import { world, ask, field, near, M, ONE } from './world';

test('STX and MIA sent straight to a rung', async function () {
  const w = await world();
  const { X, Y, Z, R, check, call, mia, stx, offer } = w;
  w.initAll();
  w.executeVia(w.PROPOSAL);
  const par = w.par();
  w.advance(1008);
  const r = R[1000];
  call('X deposits 1M', X, r, 'deposit', [Cl.uint(ONE)]);
  call('Y deposits 1M', Y, r, 'deposit', [Cl.uint(ONE)]);

  const xs = stx(X), ys = stx(Y);
  w.sendStx(1000n * M, r);
  call('Z deposits 1M after the STX gift', Z, r, 'deposit', [Cl.uint(ONE)]);
  const zs = stx(Z);
  call('X claims', X, r, 'claim');
  call('Y claims', Y, r, 'claim');
  call('Z claims', Z, r, 'claim');
  check('X got half the STX gift', stx(X) - xs, near(500n * M, 2n));
  check('Y got half the STX gift', stx(Y) - ys, near(500n * M, 2n));
  check('Z (joined after) got none of it', stx(Z) - zs, 0n);

  call('Z sends 30k MIA straight to the rung', Z, 'mock-mia', 'transfer', [Cl.uint(30000n * M), Cl.principal(Z), Cl.principal(r), Cl.none()]);
  call('anyone pushes the gift into the book', Y, r, 'push', [], '(ok true)');
  check('offer = 3M + 30k gift', field(offer(r), 'amount'), 3000000n * M + 30000n * M);
  const f = ask(3000000n * M + 30000n * M, par, 1000) / 2n;
  w.fill('half of the offer fills', f);
  const xm = mia(X), ym = mia(Y), zm = mia(Z);
  const xs1 = stx(X), ys1 = stx(Y), zs1 = stx(Z);
  call('X withdraws all', X, r, 'withdraw', [Cl.uint(10000000n * M)]);
  call('Y withdraws all', Y, r, 'withdraw', [Cl.uint(10000000n * M)]);
  call('Z withdraws all (last member)', Z, r, 'withdraw', [Cl.uint(10000000n * M)]);
  const gx = mia(X) - xm, gy = mia(Y) - ym, gz = mia(Z) - zm;
  check('X and Y got the same MIA back', gx, near(gy, 2n));
  check('X MIA within its third (gift is not minted as shares)', gx, function v(x: bigint) { return x >= 490000n * M && x <= 510000n * M; });
  check('last member Z sweeps the unaccounted gift share', gz >= gx, true);
  check('all MIA left the rung', mia(r), 0n);
  const tx = stx(X) - xs1, ty = stx(Y) - ys1, tz = stx(Z) - zs1;
  check('STX fill split three ways', tx + ty + tz, near(f, 10n));
  check('X and Y equal STX', tx, near(ty, 2n));
  console.info(`donations: ${w.count()} checks passed`);
});
