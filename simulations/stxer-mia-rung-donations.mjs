import { Cl } from '@stacks/transactions';
import { makeSim, MIA, X, Y, Z, FUNDER, SEND, BOOK, PROPOSAL, R, ONE, M, near, uint, field, ask } from './_mia-rung-setup.mjs';

const s = makeSim('mia-rung-donations');

async function main() {
  await s.setup();
  await s.initAll();
  await s.executeVia(PROPOSAL);
  const par = uint(await s.read(BOOK, '(get-par-scaled)'));
  await s.advance(1008);
  const r = R[1000];
  await s.call('X deposits 1M', X, r, 'deposit', [Cl.uint(ONE)]);
  await s.call('Y deposits 1M', Y, r, 'deposit', [Cl.uint(ONE)]);

  const xs = await s.stx(X), ys = await s.stx(Y);
  await s.call('Z sends 1000 STX straight to the rung', FUNDER, SEND, 'send', [Cl.uint(1000n * M), Cl.principal(r)]);
  await s.call('Z deposits 1M after the STX gift', Z, r, 'deposit', [Cl.uint(ONE)]);
  const zs = await s.stx(Z);
  await s.call('X claims', X, r, 'claim');
  await s.call('Y claims', Y, r, 'claim');
  await s.call('Z claims', Z, r, 'claim');
  s.check('X got half the STX gift', (await s.stx(X)) - xs, near(500n * M, 2n));
  s.check('Y got half the STX gift', (await s.stx(Y)) - ys, near(500n * M, 2n));
  s.check('Z (joined after) got none of it', (await s.stx(Z)) - zs, 0n);

  await s.call('Z sends 30k MIA straight to the rung', Z, MIA, 'transfer', [Cl.uint(30000n * M), Cl.principal(Z), Cl.principal(r), Cl.none()]);
  await s.call('anyone pushes the gift into the book', Y, r, 'push', [], '(ok true)');
  s.check('offer = 3M + 30k gift', field(await s.offer(r), 'amount'), 3000000n * M + 30000n * M);
  const f = ask(3000000n * M + 30000n * M, par, 1000) / 2n;
  await s.fill('half of the offer fills', f);
  const xm = await s.mia(X), ym = await s.mia(Y), zm = await s.mia(Z);
  const xs1 = await s.stx(X), ys1 = await s.stx(Y), zs1 = await s.stx(Z);
  await s.call('X withdraws all', X, r, 'withdraw', [Cl.uint(10000000n * M)]);
  await s.call('Y withdraws all', Y, r, 'withdraw', [Cl.uint(10000000n * M)]);
  await s.call('Z withdraws all (last member)', Z, r, 'withdraw', [Cl.uint(10000000n * M)]);
  const gx = (await s.mia(X)) - xm, gy = (await s.mia(Y)) - ym, gz = (await s.mia(Z)) - zm;
  s.check('X and Y got the same MIA back', gx, near(gy, 2n));
  s.check('X MIA within its third (gift is not minted as shares)', gx, function v(x) { return x >= 490000n * M && x <= 510000n * M; });
  s.check('last member Z sweeps the unaccounted gift share', gz >= gx, true);
  s.check('all MIA left the rung', await s.mia(r), 0n);
  const tx = (await s.stx(X)) - xs1, ty = (await s.stx(Y)) - ys1, tz = (await s.stx(Z)) - zs1;
  s.check('STX fill split three ways', tx + ty + tz, near(f, 10n));
  s.check('X and Y equal STX', tx, near(ty, 2n));
  s.done();
}
main().catch(s.fail);
