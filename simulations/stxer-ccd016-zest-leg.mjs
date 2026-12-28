// stxer-ccd016-zest-leg.mjs
// Mainnet-fork proof (nothing is broadcast) that the vault's Zest leg sells
// into Zest CLMM pool u3 through the LIVE swap-router-sbtc-stx-jing-v6-1
// (vault 098ab07: pool 3 is x = sBTC / y = wstx, so the vault sells x -> y
// with the no-cap max-price route).
//
// Pool u3 exists on mainnet but holds no liquidity. On the pool as it is:
//   Z3a a Zest slice with the mid's tick and fallback DLMM: either Zest fills
//       under the leg's floor and the whole split reverts (u3002, min-out),
//       or the Zest swap fails (0 in, 0 out) and DLMM re-sells it at or above
//       the floor; which one depends on the pool's state at the fork;
//   Z3b a Zest slice with no ticks, fallback none: Zest is skipped, nothing
//       sold -> ERR_NOTHING_SOLD u16050; the cooldown and the sats are kept;
//   Z4  the same with fallback DLMM (venue u1): the DLMM leg re-sells it.
// Then a FIXTURE: a real STX holder adds STX to one bin, the mid's when it
// quotes a seller at or above the vault's floor (mid - 1%) after Zest's 0.3%
// fee, else the next bin up. Pool 3's bin prices are sats per uSTX, so the
// mid's bin is the router's zest-tick mirrored (-(tick) - 1) and the sale
// walks the ticks up. Then:
//   Z1 router-swap-split, the whole amount on Zest with that tick: Zest fills
//      all of it, STX lands in the vault, out >= floor-out(sold - 72) at the
//      limit and >= the floor at mid - 1%.
//   Z2 router-swap-split Zest + DLMM in one call: both legs fill, one floor.
//
// FIXTURES (disclosed): base-dao patched (SetContractCode) so is-extension is
// true for the vault and sim-dao-proxy, which plays a passed proposal for the
// DAO-only calls (split, window, cooldown); DIA pushed from its real updater;
// the batch is a real sBTC transfer into the rewards treasury; the pool's STX
// comes from a real holder.
// Run: node simulations/stxer-ccd016-zest-leg.mjs
import { uintCV, intCV, listCV, noneCV, someCV, standardPrincipalCV } from "@stacks/transactions";
import {
  liveSession, freshUpdate, patchedBaseDao, repoSource, assertVaultBindsLive, makeCheck, writeResult, diaPush, num, bare, field,
  DEP, ROUTER_ID, SBTC, P, STX_WHALE, SBTC_WHALE, STRANGER, DIA, DIA_UPDATER, REWARDS_TREASURY, BASE_DAO,
} from "./_vault-live-v6-5.mjs";
import { ZEST_POOL, ZEST_POOL_ID } from "./_router-v6.mjs";

const BOOK = "ccd015-redemption-book-mia-stx", VAULT = "ccd016-swap-vault-mia-v2", PROXY = "sim-dao-proxy";
const VAULT_ID = `${DEP}.${VAULT}`, PROXY_ID = `${DEP}.${PROXY}`;
const ZWSTX = "SP1A27KFY4XERQCCRCARCYD1CC5N7M6688BSYADJ7.wstx";
const PPDF = 10_000_000_000n, SLACK = 72n, UMAX = 340282366920938463463374607431768211455n;
const NO_CAP = 295147905179352825856000000000000000000n; // the vault's zest-route price
const FUND = 200_000n, Z1 = 50_000n, Z2_ZEST = 30_000n, Z2_DLMM = 30_000n, Z3 = 20_000n;
const POOL_STX = 5_000_000_000n; // 5,000 STX in the mid's bin
const floorOut = (sats, limit) => (sats * limit) / PPDF;
const PROXY_SRC = `
(define-public (is-dao-or-extension) (ok true))
(define-public (callback (sender principal) (memo (buff 34))) (ok true))
(define-public (allow-sbtc) (contract-call? '${REWARDS_TREASURY} set-allowed '${SBTC} true))
(define-public (set-window (blocks uint)) (contract-call? '${VAULT_ID} set-window-blocks blocks))
(define-public (set-cooldown (blocks uint)) (contract-call? '${VAULT_ID} set-router-cooldown blocks))
(define-public (split (amount uint) (zest uint) (ticks (list 32 int)) (dlmm uint) (update (buff 8192)) (fallback (optional uint)))
  (contract-call? '${VAULT_ID} router-swap-split amount u0 zest ticks dlmm u0 u0 update fallback))
`;

const st = makeCheck(), check = st.check;
async function main() {
  console.log("=== ccd016 Zest leg on the live router v6-1 (pool u3 seeded on the fork) ===");
  const vaultSrc = repoSource(`contracts/extensions/${VAULT}.clar`); assertVaultBindsLive(vaultSrc);
  const S = await liveSession({ deploys: [[VAULT, vaultSrc], [BOOK, repoSource(`contracts/extensions/${BOOK}.clar`)], [PROXY, PROXY_SRC]], patches: [[BASE_DAO, await patchedBaseDao(VAULT_ID, PROXY_ID)]], check });
  const { tx, ev } = S;
  const lz = S.started(await freshUpdate(Number(S.tip0.block_time)));
  const UPD = lz.cv, MID = lz.mid, MIDWAD = MID * 100_000_000n;
  console.log(`Lazer mid ${MID} (${Number(MID) / 1e10} uSTX/sat); fork time ${S.tip0.block_time}; update at ${lz.at}`);
  const ok = (v) => String(v).startsWith("(ok");
  const status = (label, want = () => true) => ev(label, VAULT_ID, "(get-status)", want);
  const stx = async (label) => bare((await ev(label, VAULT_ID, `(stx-get-balance '${VAULT_ID})`, () => true)).raw);
  const routerPrint = (slot) => (slot.prints || "").split(" | ").find((e) => e.startsWith(`${ROUTER_ID}:`)) || "";

  await tx("DIA: push the Lazer prices, fresh", DIA_UPDATER, DIA, "set-multiple-values", [diaPush(lz.py, lz.px, BigInt(S.tip0.block_time) * 1000n)], "(ok true)");
  await tx("proxy allows sBTC on the treasury", DEP, PROXY_ID, "allow-sbtc", [], ok);

  // ---- the batch: rests, the window elapses (0-block window), splits run ----
  await tx(`whale sends ${FUND} sats to the treasury`, SBTC_WHALE, SBTC, "transfer", [uintCV(FUND), standardPrincipalCV(SBTC_WHALE), P(REWARDS_TREASURY), noneCV()], "(ok true)");
  await tx("proxy sets a 0-block window (elapsed at once)", DEP, PROXY_ID, "set-window", [uintCV(0)], "(ok true)");
  await tx("fund-from-treasury", STRANGER, VAULT_ID, "fund-from-treasury", [], (v) => ok(v) && v.includes(`(amount u${FUND})`));
  await tx("proxy sets the router cooldown to 0 (several splits in one block)", DEP, PROXY_ID, "set-cooldown", [uintCV(0)], "(ok true)");

  // Pool 3's bin price is x per y: sats per uSTX (WAD), so the bin holding the
  // mid is the router's zest-tick mirrored: tick(mid) = -(zest-tick) - 1, and
  // a sale of sBTC (x -> y) walks the ticks up (the vault's zest-route).
  const RT = BigInt((await ev("router zest-tick of the mid in uSTX per sat", ROUTER_ID, `(zest-tick u${MIDWAD})`, (v) => /^-?\d+$/.test(v))).raw);
  const TM = -RT - 1n;
  const WAD2 = 10n ** 36n;
  await ev(`bin ${TM} holds the mid: 1 / price(${TM + 1n}) <= mid < 1 / price(${TM})`, ZEST_POOL, `{ lo: (get-bin-price u${ZEST_POOL_ID} ${TM + 1n}), hi: (get-bin-price u${ZEST_POOL_ID} ${TM}) }`,
    (v) => { const lo = BigInt(v.match(/\(lo \(ok u(\d+)\)\)/)[1]), hi = BigInt(v.match(/\(hi \(ok u(\d+)\)\)/)[1]); return WAD2 / lo <= MIDWAD && MIDWAD < WAD2 / hi; });

  // ---- Z3/Z4: pool u3 as it is on mainnet (empty) ----
  await ev(`Z3 Zest quote for ${Z3} sats into the empty bin ${TM}`, ZEST_POOL, `(quote-swap-x-for-y u${ZEST_POOL_ID} ${TM} u${Z3} u${NO_CAP})`, () => true);
  const z3a = await tx(`Z3a split ${Z3} sats on Zest at the mid's bin ${TM} of the empty pool, fallback DLMM -> reverts (u3002) or DLMM re-sells it`, DEP, PROXY_ID, "split",
    [uintCV(Z3), uintCV(Z3), listCV([intCV(TM)]), uintCV(0), UPD, someCV(uintCV(1))], (v) => v === "(err u3002)" || ok(v));
  if (ok(z3a.raw)) {
    const r3 = routerPrint(z3a);
    check("Z3a Zest filled 0, DLMM sold it at or above the floor", `${r3.slice(0, 300)} / out ${num(z3a.raw, "out")}`,
      () => num(r3, "zest-in") === 0n && num(z3a.raw, "unsold") === 0n && num(z3a.raw, "out") >= floorOut(BigInt(Z3) - SLACK, num(z3a.raw, "limit-price")));
  }
  const c0 = await ev("Z3 config before Z3b (last-router-swap)", VAULT_ID, "(get last-router-swap (get-config))", () => true);
  const s0 = await status("Z3 status before Z3b");
  await tx(`Z3b split ${Z3} sats on Zest with no ticks, fallback none -> Zest skipped, nothing sold (u16050)`, DEP, PROXY_ID, "split",
    [uintCV(Z3), uintCV(Z3), listCV([]), uintCV(0), UPD, noneCV()], "(err u16050)");
  await ev("Z3 last-router-swap unchanged", VAULT_ID, "(get last-router-swap (get-config))", c0.raw);
  await status("Z3 the sats stayed", (v) => field(v, "sbtc-balance") === field(s0.raw, "sbtc-balance"));
  const z4 = await tx(`Z4 Zest with no ticks, fallback DLMM (u1): Zest fills 0, DLMM re-sells all ${Z3}`, DEP, PROXY_ID, "split",
    [uintCV(Z3), uintCV(Z3), listCV([]), uintCV(0), UPD, someCV(uintCV(1))], ok);
  const r4 = routerPrint(z4);
  check("Z4 Zest 0, the fallback sold it (unsold 0)", `${r4.slice(0, 300)} / unsold ${num(z4.raw, "unsold")}`, () => num(r4, "zest-in") === 0n && num(z4.raw, "unsold") === 0n);

  // ---- Z1/Z2: a real STX holder seeds the mid's bin ----
  await ev("pool u3 is sBTC (x) / wstx (y)", ZEST_POOL, `(get-pool u${ZEST_POOL_ID})`, (v) => v.includes(`(token-x ${SBTC})`) && v.includes(`(token-y ${ZWSTX})`));
  await ev("pool u3 holds no sBTC on mainnet", SBTC, `(get-balance '${ZEST_POOL})`, "(ok u0)");
  // The mid's bin pays a seller somewhere inside its 1% range, less Zest's
  // 0.3% fee, and the vault's floor is mid - 1%: when the mid's bin quotes
  // under the floor (+0.1% margin), the STX goes one bin up (more STX per sat).
  const seed = (t, label) => tx(`FIXTURE a real STX holder adds ${POOL_STX / 1_000_000n} STX (y only) to bin ${t}${label}`, STX_WHALE, ZEST_POOL, "add-to-position",
    [P(SBTC), P(ZWSTX), uintCV(ZEST_POOL_ID), intCV(t), uintCV(0), uintCV(POOL_STX), uintCV(0), uintCV(UMAX), uintCV(1)], ok);
  const quote = async (t) => num((await ev(`quote ${Z1} sats into bin ${t}`, ZEST_POOL, `(quote-swap-x-for-y u${ZEST_POOL_ID} ${t} u${Z1} u${NO_CAP})`, () => true)).raw, "out");
  const FLOOR_Z1 = floorOut(Z1, (MID * 99n) / 100n) + floorOut(Z1, MID) / 1000n;
  let SEED = TM;
  await seed(TM, " (the mid's bin)");
  if ((await quote(TM)) < FLOOR_Z1) { SEED = TM - 1n; await seed(SEED, " (one bin up: the mid's bin pays under the floor)"); }
  check(`bin ${SEED} quotes ${Z1} sats at or above the vault's floor`, await quote(SEED), (o) => o >= FLOOR_Z1);
  await ev(`bin ${SEED} holds the STX`, ZEST_POOL, `(get balance-y (unwrap-panic (get-pool-balances u${ZEST_POOL_ID} ${SEED})))`, (v) => bare(v) >= POOL_STX);

  const stx0 = await stx("vault STX before Z1");
  const z1 = await tx(`Z1 split ${Z1} sats all on Zest, ticks (${SEED})`, DEP, PROXY_ID, "split", [uintCV(Z1), uintCV(Z1), listCV([intCV(SEED)]), uintCV(0), UPD, noneCV()], ok);
  const stx1 = await stx("vault STX after Z1");
  const z1Out = num(z1.raw, "out"), z1Unsold = num(z1.raw, "unsold"), limit = num(z1.raw, "limit-price"), z1Sold = Z1 - z1Unsold;
  const r1 = routerPrint(z1);
  check("Z1 the router's Zest leg filled all of it (zest-in = amount)", r1.slice(0, 400), () => num(r1, "zest-in") === Z1);
  check("Z1 sold everything on Zest (unsold 0)", z1Unsold, (u) => u === 0n);
  check("Z1 out >= floor-out(sold - 72) at the vault's limit", `out ${z1Out}, floor ${floorOut(z1Sold - SLACK, limit)}`, () => z1Out >= floorOut(z1Sold - SLACK, limit));
  check("Z1 vault STX rose by exactly out", stx1 - stx0, (d) => d === z1Out);
  check("Z1 price near the mid: out >= floor-out(sold) at mid - 1%", z1Out, (o) => o >= floorOut(z1Sold, (MID * 99n) / 100n));

  const z2 = await tx(`Z2 split ${Z2_ZEST + Z2_DLMM} sats: ${Z2_ZEST} Zest (tick ${SEED}) + ${Z2_DLMM} DLMM`, DEP, PROXY_ID, "split",
    [uintCV(Z2_ZEST + Z2_DLMM), uintCV(Z2_ZEST), listCV([intCV(SEED)]), uintCV(Z2_DLMM), UPD, noneCV()], ok);
  const r2 = routerPrint(z2);
  check("Z2 both legs filled (zest-in > 0, dlmm-in > 0)", r2.slice(0, 400), () => num(r2, "zest-in") > 0n && num(r2, "dlmm-in") > 0n);
  const z2Sold = Z2_ZEST + Z2_DLMM - num(z2.raw, "unsold");
  check("Z2 out >= floor-out(sold - 72)", num(z2.raw, "out"), (o) => o >= floorOut(z2Sold - SLACK, num(z2.raw, "limit-price")));

  await status("vault after the splits");
  writeResult("zest-leg", st, S, { mid: String(MID), midTick: String(TM), seedTick: String(SEED), poolStx: String(POOL_STX) });
}
main().catch((e) => { console.error(e); process.exit(1); });
