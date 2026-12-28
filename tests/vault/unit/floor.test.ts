import {describe, it, expect} from 'vitest';
import {boot, Cl, u, ok} from './setup';

// The mocks price sBTC at 1 uSTX per sat. The router is told what to pay, whatever
// minimum the vault gave it, so only the vault's own check after the sale is left.
const bps = (sats: number, off: number) => Math.floor(sats * (10000 - off) / 10000);
const empty = Cl.bufferFromHex('');
const SALES: [string, string, any[], number, (unsold: number) => number][] = [
 // 1% slippage, and 72 sats of rounding allowance
 ['router-swap', 'the whole balance', [empty], 0, (unsold) => bps(10000 - unsold - 72, 100)],
 ['router-swap', '1,500 sats unsold', [empty], 1500, (unsold) => bps(10000 - unsold - 72, 100)],
 // 1% on every leg but Velar's 0.6%; what is unsold comes off the other legs
 ['router-swap-split', 'every leg', [u(10000), u(4000), u(0), Cl.list([]), u(2000), u(1000), u(3000), empty, Cl.none()], 0,
  (unsold) => bps(7000 - unsold, 100) + bps(3000, 60)],
 ['router-swap-split', '1,500 sats of the Jing leg unsold', [u(10000), u(4000), u(0), Cl.list([]), u(2000), u(1000), u(3000), empty, Cl.none()], 1500,
  (unsold) => bps(7000 - unsold, 100) + bps(3000, 60)],
 // 10% under DIA
 ['router-swap-split-dia', 'every leg', [u(10000), u(2000), Cl.list([Cl.int(1)]), u(3000), u(2000), u(3000), Cl.none()], 0,
  (unsold) => bps(10000 - unsold, 1000)],
 ['router-swap-split-dia', '1,500 sats of the Zest leg unsold', [u(10000), u(2000), Cl.list([Cl.int(1)]), u(3000), u(2000), u(3000), Cl.none()], 1500,
  (unsold) => bps(10000 - unsold, 1000)],
];

describe('vault: a router that pays less than the floor', () => {
 it.each(SALES)('%s, %s: the exact floor is accepted, 1 uSTX less is refused and undone', async (fn, _, args, unsold, floorOf) => {
  // Arrange
  const {sim, fund, elapsed, call, cp, balance, authority} = await boot();
  const stx = (who: string) => sim.getAssetsMap().get('STX')?.get(who) ?? 0n;
  fund(10000); elapsed();
  const floor = floorOf(unsold);
  const tick = sim.getDataVar(cp('vault'), 'last-router-swap');
  ok(call('router', 'set-sale', [u(floor - 1), u(unsold)]));
  // Act
  const refused = call('vault', fn, args, authority);
  // Assert
  expect(refused.result).toEqual(Cl.error(u(16047)));
  expect(balance(cp('vault'))).toBe(10000n);
  expect(stx(cp('vault'))).toBe(0n);
  expect(sim.getDataVar(cp('vault'), 'last-router-swap')).toEqual(tick);
  // Act
  ok(call('router', 'set-sale', [u(floor), u(unsold)]));
  ok(call('vault', fn, args, authority));
  // Assert
  expect(balance(cp('vault'))).toBe(BigInt(unsold));
  expect(stx(cp('vault'))).toBe(BigInt(floor));
 });
});
