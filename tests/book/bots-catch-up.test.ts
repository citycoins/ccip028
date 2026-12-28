import { test } from 'vitest';
import assert from 'node:assert/strict';
import { Cl, cvToString } from '@stacks/transactions';
import { B, M, STX, ok, u, world } from '../lib/book-world.ts';
// @ts-ignore: plain JavaScript
import { DEFAULTS as CLAIM, runRounds } from '../../bots/claim-bot.mjs';
// @ts-ignore: plain JavaScript
import { DEFAULTS as ARB, plan as arbPlan } from '../../bots/redeem-arb.mjs';

// The bots' own planning code on a book whose sellers are over 50 fills behind:
// the claim bot claims again until nobody is, and `redeem-arb --withdraw`
// claims before it withdraws (the book refuses a withdrawal before that).
async function behind(fills: number) {
  const w = await world();
  const [a, b, c] = w.wallets;
  for (const who of [a, b]) ok(w.call('deposit', [u(20), u(5n * M)], who));
  for (let i = 0; i < fills; i++) {
    ok({ result: w.sim.transferSTX(2n * STX, w.book, w.admin).result });
    const n = Number((w.sim.callReadOnlyFn(B, 'get-info', [], w.admin).result as any).value['closes-at'].value) - w.sim.burnBlockHeight;
    if (n > 0) w.sim.mineEmptyBurnBlocks(n);
    ok(w.call('clear'));
  }
  const vault = `${w.admin}.ccd016-swap-vault-mia-v2`;
  const reader = {
    async ro(id: string, fn: string, args: any[]) {
      // redeem-arb reads the ALEX pool too, which plays no part in a withdrawal
      if (fn === 'get-pool-details') return Cl.ok(Cl.tuple(Object.fromEntries(
        ['balance-x', 'balance-y', 'fee-rate-x', 'threshold-x', 'max-in-ratio', 'max-out-ratio'].map((k) => [k, u(1)]))));
      if (fn === 'is-blocklisted-or-default') return Cl.bool(false);
      return w.sim.callReadOnlyFn(id.split('.')[1], fn, args, w.admin).result;
    },
    stx: async (who: string) => w.stx(who),
    burnHeight: async () => BigInt(w.sim.burnBlockHeight),
  };
  const send = (calls: any[], who: string) => calls.map((x) => {
    const r = w.sim.callPublicFn(x.contract.split('.')[1], x.fn, x.args, who);
    assert.equal(r.result.type, 'ok', `${x.label}: ${cvToString(r.result)}`);
    return x.fn;
  });
  return { w, a, b, c, reader, send, cfg: { book: w.book, vault } };
}

test('claim-bot claims again until a seller 120 fills behind has caught up', async () => {
  const { w, a, b, c, reader, send, cfg } = await behind(120);
  const before = w.stx(a);
  const sent: string[][] = [];
  // a high minimum: only `fillsLeft` makes it claim
  const r = await runRounds({
    reader, caller: c, sellers: async () => [a, b, c], cfg: { ...CLAIM, ...cfg, minClaimUstx: 1_000_000n * STX }, log: () => {},
    execute: async (calls: any[]) => { sent.push(send(calls, c)); return true; }, idle: async () => false, maxRounds: 10,
  } as any);
  assert.equal(r.stop, 'idle');
  assert.deepEqual(sent, [['claim-many'], ['claim-many']]);
  assert.equal(w.view(a)['fills-left'], 0n);
  assert.ok(w.stx(a) > before && w.view(a).ustx > 0n); // the last 20 fills are under the minimum
});

test('redeem-arb --withdraw claims first when it is over 50 fills behind', async () => {
  const { w, a, reader, send, cfg } = await behind(55);
  const next = async () => send((await arbPlan(reader as any, a, { ...ARB, ...cfg }, { withdraw: true })).calls, a);
  assert.deepEqual(await next(), ['claim']);
  assert.deepEqual(await next(), ['withdraw']);
  assert.deepEqual(await next(), []);
  assert.equal(w.view(a), null);
});
