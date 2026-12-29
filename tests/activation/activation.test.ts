import { test, expect } from 'vitest';
import { initSimnet } from '@stacks/clarinet-sdk';
import { Cl, cvToString } from '@stacks/transactions';
import { readFileSync } from 'node:fs';
import { track } from '../lib/coverage';

const PROPOSAL = 'ccip028-activate-mia-fair-redemption';
const BOOK = 'ccd015-redemption-book-mia-stx';
const VAULT = 'ccd016-swap-vault-mia-v2';
const DAO = 'SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH';
// Mainnet requirements (see build.py); the DAO deployer is base-dao's initial executive.
const BASE_DAO = `${DAO}.base-dao`;
const DIRECT = `${DAO}.ccd001-direct-execute`;
const TREASURY = `${DAO}.ccd002-treasury-mia-rewards-v3`;
const BACKING = ['ST3NBRSFKX28FQ2ZJ1MAKX58HKHSDGNV5N7R21XCP', 'STNHKEPYEPJ8ET55ZZ0M5A34J0R3N5FM2CMMMAZ6'];

const CCD013 = 'SP2PABAF9FTAJYNFZH93XENAJ8FVY99RRM50D2JG9.ccd013-burn-to-exit-mia';
function result(receipt: any) { return cvToString(receipt.result); }
// clarinet-sdk 4 returns (ok true) for a deploy; 3.x returned true
const deployed = (receipt: any) => ['true', '(ok true)'].includes(result(receipt));
// test proposals deploy as Clarity 7 (Epoch 4.1 accepts only Clarity 7)
const PROPOSAL_CLARITY = 7;
function ok(receipt: any) { expect(result(receipt)).toMatch(/^\(ok /); return receipt.result.value; }

async function setup() {
  const sim = await initSimnet('tests/.build/activation/Clarinet.toml', true, { trackCoverage: true, trackCosts: process.env.TEST_COSTS === '1' });
  track(sim, 'activation');
  const accounts = sim.getAccounts();
  const deployer = accounts.get('deployer')!;
  const approvers: string[] = [];
  for (let index = 1; index <= 5; index++) approvers.push(accounts.get(`wallet_${index}`)!);
  const stranger = accounts.get('wallet_6')!;
  function cp(name: string) { return Cl.contractPrincipal(deployer, name); }
  function call(name: string, fn: string, args: any[] = [], sender = stranger) {
    return sim.callPublicFn(name, fn, args, sender);
  }
  function read(name: string, fn: string, args: any[] = []) {
    return sim.callReadOnlyFn(name, fn, args, stranger).result;
  }
  function signal(sender: string, proposal = PROPOSAL) { return call(DIRECT, 'direct-execute', [cp(proposal)], sender); }
  function activate() { for (const who of approvers.slice(0, 3)) ok(signal(who)); }
  function stx(who: string) { return sim.getAssetsMap().get('STX')?.get(who) ?? 0n; }
  function ft(who: string) { return read('mock-ft', 'get-balance', [Cl.principal(who)]).value.value; }
  function extension(name: string) { return cvToString(read(BASE_DAO, 'is-extension', [name.includes('.') ? Cl.principal(name) : cp(name)])); }
  ok(call('bootstrap', 'configure', [Cl.list(approvers.map(function principal(who) { return Cl.principal(who); }))], deployer));
  ok(call(BASE_DAO, 'construct', [cp('bootstrap')], DAO));
  return { sim, deployer, approvers, stranger, cp, call, read, signal, activate, stx, ft, extension };
}

test('strangers, deployer and approvers cannot invoke activation directly or through a proxy', async function () {
  const w = await setup();
  for (const who of [w.stranger, w.deployer, w.approvers[0]]) {
    expect(result(w.call(PROPOSAL, 'execute', [Cl.principal(w.approvers[0])], who))).toBe('(err u28000)');
    expect(result(w.call('forwarder', 'run', [Cl.principal(who)], who))).toBe('(err u28000)');
    expect(result(w.call(BASE_DAO, 'execute', [w.cp(PROPOSAL), Cl.principal(who)], who))).toBe('(err u900)');
  }
  expect(result(w.signal(w.stranger))).toBe('(err u1001)');
  expect(w.extension(VAULT)).toBe('false');
  expect(w.extension(CCD013)).toBe('true');
  expect(cvToString(w.read(BOOK, 'get-par-scaled'))).toBe('u0');
});

test('three distinct approvers activate without a vote; duplicates do not count; no funds move', async function () {
  const w = await setup();
  const treasury = TREASURY;
  ok(w.call('mock-ft', 'mint', [Cl.uint(123456), Cl.principal(TREASURY)]));
  const backing = w.read(BOOK, 'get-treasury-balance');
  const par = w.read(BOOK, 'calculate-par').value;
  expect(result(w.signal(w.approvers[0]))).toBe('(ok u1)');
  expect(result(w.signal(w.approvers[0]))).toBe('(ok u1)');
  expect(result(w.signal(w.approvers[1]))).toBe('(ok u2)');
  expect(w.extension(VAULT)).toBe('false');
  expect(cvToString(w.read(BOOK, 'get-par-scaled'))).toBe('u0');
  expect(w.read(BOOK, 'get-info').value['min-deposit']).toEqual(Cl.uint(100000000000n));
  expect(result(w.signal(w.approvers[2]))).toBe('(ok u3)');
  // CCIP-028 lowers the book's 100,000 MIA default to 10,000 MIA
  expect(w.read(BOOK, 'get-info').value['min-deposit']).toEqual(Cl.uint(10000000000n));
  expect(w.extension(VAULT)).toBe('true');
  // ccd013 is off: the book is the only redemption path
  expect(w.extension(CCD013)).toBe('false');
  expect(w.extension(BOOK)).toBe('false');
  expect(w.extension(PROPOSAL)).toBe('false');
  expect(w.read(BOOK, 'get-par-scaled')).toEqual(par);
  expect(w.read(BOOK, 'get-treasury-balance')).toEqual(backing);
  expect(cvToString(w.read(TREASURY, 'is-allowed', [w.cp('mock-ft')]))).toBe('true');
  expect(w.ft(treasury)).toBe(123456n);
  expect(w.ft(`${w.deployer}.${VAULT}`)).toBe(0n);
  expect(w.read(VAULT, 'get-clock').value['batch-start']).toEqual(Cl.none());
  const config = w.read(VAULT, 'get-config').value;
  const expected = { 'window-blocks': 288, 'leeway-bps': 1000, 'slippage-bps': 100,
    'max-chunk-sats': 1000000, 'maker-spread-bps': 1, 'dia-band-bps': 1000,
    'router-cooldown-blocks': 1, 'no-pyth-slippage-bps': 1000, 'pyth-fee-budget': 0 };
  for (const [name, amount] of Object.entries(expected)) expect(config[name]).toEqual(Cl.uint(amount));
  expect(cvToString(w.read(DIRECT, 'get-signals-required'))).toBe('u3');
});

test('activation works with an empty rewards treasury and cannot execute twice', async function () {
  const w = await setup();
  w.activate();
  expect(result(w.signal(w.approvers[3]))).toBe('(err u901)');
  expect(cvToString(w.read(DIRECT, 'get-signals', [w.cp(PROPOSAL)]))).toBe('u3');
  expect(result(w.call(VAULT, 'fund-from-treasury'))).toBe('(err u16010)');
});

test('a separately deployed copy cannot reinitialize an already active book', async function () {
  const w = await setup();
  w.activate();
  const snapshot = w.read(BOOK, 'get-par-scaled');
  const source = readFileSync(`tests/.build/activation/contracts/${PROPOSAL}.clar`, 'utf8');
  expect(deployed(w.sim.deployContract('activation-copy', source, { clarityVersion: PROPOSAL_CLARITY }, w.deployer))).toBe(true);
  ok(w.signal(w.approvers[0], 'activation-copy'));
  ok(w.signal(w.approvers[1], 'activation-copy'));
  expect(result(w.signal(w.approvers[2], 'activation-copy'))).toBe('(err u28001)');
  expect(w.read(BOOK, 'get-par-scaled')).toEqual(snapshot);
});

// The earlier deployment (exact mainnet sources, see build.py). On mainnet its proposal has one signal.
const EARLIER = { book: 'earlier-book', vault: 'earlier-vault', proposal: 'earlier-proposal' };

test('activation shuts off the earlier deployment: its proposal can never run', async function () {
  const w = await setup();
  expect(result(w.signal(w.approvers[0], EARLIER.proposal))).toBe('(ok u1)');
  expect(cvToString(w.read(EARLIER.book, 'get-par-scaled'))).toBe('u0');
  w.activate();
  // par is set, which its proposal refuses, and the book is paused, so that nobody can sell into it
  expect(w.read(EARLIER.book, 'get-par-scaled')).toEqual(w.read(BOOK, 'get-par-scaled'));
  expect(w.read(EARLIER.book, 'get-info').value.paused).toEqual(Cl.bool(true));
  const mia = 100000000000n;
  ok(w.call('mock-mia', 'mint', [Cl.uint(mia), Cl.principal(w.stranger)]));
  expect(result(w.call(EARLIER.book, 'place-offer', [Cl.uint(mia), Cl.uint(1)]))).toBe('(err u15007)');

  // the two missing signals: the third fails, whoever sends it, and is not counted
  expect(result(w.signal(w.approvers[1], EARLIER.proposal))).toBe('(ok u2)');
  for (const who of w.approvers.slice(2)) expect(result(w.signal(who, EARLIER.proposal))).toBe('(err u28001)');
  expect(cvToString(w.read(DIRECT, 'get-signals', [w.cp(EARLIER.proposal)]))).toBe('u2');
  expect(cvToString(w.read(BASE_DAO, 'executed-at', [w.cp(EARLIER.proposal)]))).toBe('none');

  // so its vault gets nothing, and the sBTC goes to the vault of this proposal
  ok(w.call('mock-ft', 'mint', [Cl.uint(100000), Cl.principal(TREASURY)]));
  expect(w.extension(EARLIER.vault)).toBe('false');
  expect(result(w.call(EARLIER.vault, 'fund-from-treasury'))).toBe('(err u2000)');
  ok(w.call(VAULT, 'fund-from-treasury'));
  expect(w.ft(`${w.deployer}.${VAULT}`)).toBe(100000n);
});

test('activation also shuts off the earlier deployment if its proposal ran first (control: its vault takes the sBTC)', async function () {
  const w = await setup();
  const earlierVault = `${w.deployer}.${EARLIER.vault}`;
  for (const who of w.approvers.slice(0, 3)) ok(w.signal(who, EARLIER.proposal));
  // control: without this proposal, anyone moves the treasury's sBTC into the earlier vault
  ok(w.call('mock-ft', 'mint', [Cl.uint(100000), Cl.principal(TREASURY)]));
  ok(w.call(EARLIER.vault, 'fund-from-treasury'));
  expect(w.ft(earlierVault)).toBe(100000n);
  const mia = 100000000000n;
  ok(w.call('mock-mia', 'mint', [Cl.uint(mia), Cl.principal(w.stranger)]));
  ok(w.call(EARLIER.book, 'place-offer', [Cl.uint(mia), Cl.uint(1)]));

  w.activate();
  expect(w.extension(EARLIER.vault)).toBe('false');
  expect(w.extension(VAULT)).toBe('true');
  ok(w.call('mock-ft', 'mint', [Cl.uint(50000), Cl.principal(TREASURY)]));
  expect(result(w.call(EARLIER.vault, 'fund-from-treasury'))).toBe('(err u2000)');
  expect(w.ft(earlierVault)).toBe(100000n);
  ok(w.call(VAULT, 'fund-from-treasury'));
  expect(w.ft(`${w.deployer}.${VAULT}`)).toBe(50000n);
  // whoever sold into the earlier book gets the MIA back while it is paused
  expect(result(w.call(EARLIER.book, 'cross-book'))).toBe('(err u15007)');
  ok(w.call(EARLIER.book, 'cancel-offer'));
  expect(w.read('mock-mia', 'get-balance', [Cl.principal(w.stranger)]).value).toEqual(Cl.uint(mia));
});

test('the existing Direct Execute sunset still prevents activation', async function () {
  const w = await setup();
  ok(w.signal(w.approvers[0]));
  ok(w.signal(w.approvers[1]));
  w.sim.mineEmptyBurnBlocks(1001);
  expect(result(w.signal(w.approvers[2]))).toBe('(err u1002)');
  expect(w.extension(VAULT)).toBe('false');
});

test('failed par initialization rolls back extension, allowlist, proposal execution and final signal', async function () {
  const w = await setup();
  const saved: bigint[] = [];
  for (const who of BACKING) {
    const balance = w.stx(who); saved.push(balance);
    if (balance > 0n) ok(w.sim.transferSTX(balance, w.deployer, who));
  }
  expect(cvToString(w.read(BOOK, 'calculate-par'))).toBe('none');
  ok(w.signal(w.approvers[0])); ok(w.signal(w.approvers[1]));
  expect(result(w.signal(w.approvers[2]))).toBe('(err u15012)');
  expect(w.extension(VAULT)).toBe('false');
  expect(w.extension(CCD013)).toBe('true');
  expect(cvToString(w.read(TREASURY, 'is-allowed', [w.cp('mock-ft')]))).toBe('false');
  expect(cvToString(w.read(BASE_DAO, 'executed-at', [w.cp(PROPOSAL)]))).toBe('none');
  expect(cvToString(w.read(DIRECT, 'get-signals', [w.cp(PROPOSAL)]))).toBe('u2');
  expect(cvToString(w.read(DIRECT, 'has-signalled', [w.cp(PROPOSAL), Cl.principal(w.approvers[2])]))).toBe('false');
  for (let i = 0; i < BACKING.length; i++) if (saved[i] > 0n) ok(w.sim.transferSTX(saved[i], BACKING[i], w.deployer));
  expect(result(w.signal(w.approvers[2]))).toBe('(ok u3)');
});

test('treasury withdrawals and governance settings remain inaccessible to ordinary callers', async function () {
  const w = await setup();
  ok(w.call('mock-ft', 'mint', [Cl.uint(100000), Cl.principal(TREASURY)]));
  expect(result(w.call(VAULT, 'fund-from-treasury'))).toBe('(err u2000)');
  w.activate();
  expect(result(w.call(TREASURY, 'withdraw-ft', [w.cp('mock-ft'), Cl.uint(1), Cl.principal(w.stranger)]))).toBe('(err u2000)');
  expect(result(w.call(BOOK, 'update-par'))).toBe('(err u15000)');
  expect(result(w.call(VAULT, 'set-pyth-fee-budget', [Cl.uint(1)]))).toBe('(err u16000)');
  expect(result(w.call(VAULT, 'dao-recall-sbtc'))).toBe('(err u16000)');
  ok(w.call(VAULT, 'fund-from-treasury'));
  expect(w.ft(`${w.deployer}.${VAULT}`)).toBe(100000n);
});

test('permissionless funding, maker placement, expired-window swap, book funding and MIA burn', async function () {
  const w = await setup();
  const mia = 100000000000n;
  ok(w.call('mock-mia', 'mint', [Cl.uint(mia), Cl.principal(w.stranger)]));
  const activatedAt = BigInt(w.sim.burnBlockHeight);
  w.activate();
  // activation's update-par opens epoch 1: a week to deposit before the first clear
  const closesAt = activatedAt + 1008n;
  expect(w.read(BOOK, 'get-info').value['closes-at']).toEqual(Cl.uint(closesAt));
  ok(w.call(BOOK, 'deposit', [Cl.uint(49), Cl.uint(mia)]));
  ok(w.call('mock-ft', 'mint', [Cl.uint(100000), Cl.principal(TREASURY)]));
  ok(w.sim.transferSTX(1000000000n, `${w.deployer}.mock-router`, w.deployer));
  ok(w.call(VAULT, 'fund-from-treasury'));
  const update = Cl.buffer(new Uint8Array());
  ok(w.call(VAULT, 'jing-place', [update]));
  expect(result(w.call(VAULT, 'router-swap', [update]))).toBe('(err u16031)');
  w.sim.mineEmptyBurnBlocks(289);
  ok(w.call(VAULT, 'jing-reclaim', [Cl.some(update)]));
  ok(w.call(VAULT, 'router-swap', [update]));
  const proceeds = w.stx(`${w.deployer}.${VAULT}`);
  expect(proceeds).toBeGreaterThanOrEqual(100000000n);
  ok(w.call(VAULT, 'fuel-fair-book'));
  expect(w.stx(`${w.deployer}.${BOOK}`)).toBe(proceeds);
  expect(result(w.call(BOOK, 'clear'))).toBe('(err u15032)');
  w.sim.mineEmptyBurnBlocks(Number(closesAt) - w.sim.burnBlockHeight);
  const cleared = ok(w.call(BOOK, 'clear')).value;
  const acquired = cleared.acquired.value, spent = cleared.spent.value;
  expect(acquired).toBeGreaterThan(0n);
  expect(spent).toBeLessThanOrEqual(proceeds);
  const before = w.stx(w.stranger);
  ok(w.call(BOOK, 'claim'));
  expect(w.stx(w.stranger) - before).toBe(spent);
  // the first 4,500 uMIA (test-scale dev cap) are kept for the developers, the rest is burned
  expect(w.read('mock-mia', 'get-burned')).toEqual(Cl.uint(acquired - 4500n));
  expect(w.ft(`${w.deployer}.${VAULT}`)).toBe(0n);
  expect(w.stx(`${w.deployer}.${VAULT}`)).toBe(0n);
});

for (const disable of [false, true]) {
  test(`mw4761 recall ${disable ? 'disables the vault first and blocks re-funding' : 'alone is undone by permissionless re-funding (control)'}`, async function () {
    // Arrange: real base-dao/direct-execute and treasury withdrawal policies.
    const w = await setup();
    w.activate();
    ok(w.call('mock-ft', 'mint', [Cl.uint(100000), Cl.principal(TREASURY)]));
    ok(w.call(VAULT, 'fund-from-treasury'));
    const proposal = disable ? 'disable-and-recall' : 'recall-only';
    const code = `(impl-trait '${DAO}.proposal-trait.proposal-trait)
      (define-public (execute (sender principal))
        (begin
          (asserts! (is-eq contract-caller '${BASE_DAO}) (err u1))
          ${disable ? `(try! (contract-call? '${BASE_DAO} set-extension .${VAULT} false))` : ''}
          (try! (contract-call? .${VAULT} dao-recall-sbtc))
          (ok true)))`;
    expect(deployed(w.sim.deployContract(proposal, code, { clarityVersion: PROPOSAL_CLARITY }, w.deployer))).toBe(true);
    ok(w.signal(w.approvers[0], proposal));
    ok(w.signal(w.approvers[1], proposal));
    expect(w.extension(VAULT)).toBe('true');
    expect(w.ft(`${w.deployer}.${VAULT}`)).toBe(100000n);

    // Act: the third distinct approver executes both actions in the same proposal.
    expect(result(w.signal(w.approvers[2], proposal))).toBe('(ok u3)');

    // Assert: recall still authenticates through tx-sender = base-dao after disable.
    expect(w.extension(VAULT)).toBe(disable ? 'false' : 'true');
    expect(w.ft(`${w.deployer}.${VAULT}`)).toBe(0n);
    expect(w.ft(TREASURY)).toBe(100000n);
    expect(w.read(VAULT, 'get-clock').value['batch-start']).toEqual(Cl.none());
    expect(w.read(TREASURY, 'is-allowed', [w.cp('mock-ft')])).toEqual(Cl.bool(true));
    const beforeClock = w.read(VAULT, 'get-clock');
    const refund = w.call(VAULT, 'fund-from-treasury');
    if (disable) {
      expect(result(refund)).toBe('(err u2000)');
      expect(w.ft(TREASURY)).toBe(100000n);
      expect(w.ft(`${w.deployer}.${VAULT}`)).toBe(0n);
      expect(w.read(VAULT, 'get-clock')).toEqual(beforeClock);
    } else {
      expect(ok(refund).value.payload.value.opened).toEqual(Cl.bool(true));
      expect(w.ft(TREASURY)).toBe(0n);
      expect(w.ft(`${w.deployer}.${VAULT}`)).toBe(100000n);
    }
  });
}

test('mw4761 book STX recall requires DAO authority and sends the whole budget to the rewards treasury', async function () {
  // Arrange: the activation fixture rebinds the mining treasury to BACKING[0]; rewards is the real ccd002-treasury-mia-rewards-v3.
  const w = await setup();
  w.activate();
  const book = `${w.deployer}.${BOOK}`;
  const miningBefore = w.stx(BACKING[0]);
  const rewardsBefore = w.stx(TREASURY);
  ok(w.sim.transferSTX(1234567n, book, w.deployer));
  for (const sender of [w.stranger, w.deployer, w.approvers[0]]) {
    expect(result(w.call(BOOK, 'dao-recall-stx', [], sender))).toBe('(err u15000)');
    expect(w.stx(book)).toBe(1234567n);
  }
  const source = `(impl-trait '${DAO}.proposal-trait.proposal-trait)
    (define-public (execute (sender principal))
      (begin
        (asserts! (is-eq contract-caller '${BASE_DAO}) (err u1))
        (try! (contract-call? .${BOOK} dao-recall-stx))
        (ok true)))`;
  expect(deployed(w.sim.deployContract('recall-book-stx', source, { clarityVersion: PROPOSAL_CLARITY }, w.deployer))).toBe(true);
  ok(w.signal(w.approvers[0], 'recall-book-stx'));
  ok(w.signal(w.approvers[1], 'recall-book-stx'));

  // Act.
  expect(result(w.signal(w.approvers[2], 'recall-book-stx'))).toBe('(ok u3)');

  // Assert: all STX goes back to rewards; the mining treasury never changes.
  expect(w.stx(book)).toBe(0n);
  expect(w.stx(TREASURY)).toBe(rewardsBefore + 1234567n);
  expect(w.stx(BACKING[0])).toBe(miningBefore);
  // A second, independently approved proposal reaches the empty-budget guard.
  expect(deployed(w.sim.deployContract('recall-empty-book', source, { clarityVersion: PROPOSAL_CLARITY }, w.deployer))).toBe(true);
  ok(w.signal(w.approvers[0], 'recall-empty-book'));
  ok(w.signal(w.approvers[1], 'recall-empty-book'));
  expect(result(w.signal(w.approvers[2], 'recall-empty-book'))).toBe('(err u15010)');
  expect(w.stx(TREASURY)).toBe(rewardsBefore + 1234567n);
  expect(w.stx(BACKING[0])).toBe(miningBefore);
});

test('a contract that is not a DAO extension cannot drive the vault, whoever signs', async function () {
  // Arrange: an active, funded vault and an attacker contract that relays the DAO-only calls.
  const w = await setup();
  w.activate();
  ok(w.call('mock-ft', 'mint', [Cl.uint(500000), Cl.principal(TREASURY)]));
  ok(w.call(VAULT, 'fund-from-treasury'));
  const vault = `${w.deployer}.${VAULT}`;
  const held = w.ft(vault);
  expect(held).toBe(500000n);
  const config = w.read(VAULT, 'get-config');
  const attacker = `(define-public (sweep) (contract-call? '${vault} sweep))
    (define-public (recall) (contract-call? '${vault} dao-recall-sbtc))
    (define-public (window) (contract-call? '${vault} set-window-blocks u0))`;
  expect(deployed(w.sim.deployContract('attacker', attacker, { clarityVersion: PROPOSAL_CLARITY }, w.stranger))).toBe(true);
  const relay = `${w.stranger}.attacker`;

  // Act and assert: refused for every signer, including an approver and the deployer.
  for (const sender of [w.stranger, w.deployer, w.approvers[0]]) {
    for (const fn of ['sweep', 'recall', 'window']) {
      expect(result(w.call(relay, fn, [], sender))).toBe('(err u16000)');
    }
  }
  expect(w.ft(vault)).toBe(held);
  expect(w.ft(TREASURY)).toBe(0n);
  expect(w.read(VAULT, 'get-config')).toEqual(config);

  // Control: the same call made by a DAO-approved proposal goes through.
  const proposal = `(impl-trait '${DAO}.proposal-trait.proposal-trait)
    (define-public (execute (sender principal))
      (begin
        (asserts! (is-eq contract-caller '${BASE_DAO}) (err u1))
        (try! (contract-call? .${VAULT} set-window-blocks u0))
        (ok true)))`;
  expect(deployed(w.sim.deployContract('window-zero', proposal, { clarityVersion: PROPOSAL_CLARITY }, w.deployer))).toBe(true);
  for (const who of w.approvers.slice(0, 3)) ok(w.signal(who, 'window-zero'));
  expect(w.read(VAULT, 'get-config').value['window-blocks']).toEqual(Cl.uint(0));
});
