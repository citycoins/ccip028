// Run the mainnet-fork simulations: node simulations/run.mjs [name-filter ...]
// Each script forks the Stacks mainnet tip on stxer (nothing is broadcast)
// and writes its report under simulations/results/. Logs go to
// simulations/.logs/<script>.log; the exit code is non-zero if any failed.
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';

const DIR = path.dirname(new URL(import.meta.url).pathname);
const LOGS = path.join(DIR, '.logs');
const RUNS = [
  ['stxer-ccip028-activation.mjs'],
  ['stxer-ccip028-recall-fix.mjs'],
  ['stxer-ccd015-stx-par-check.mjs'],
  ['stxer-ccd015-pool-book.mjs'],
  ['stxer-ccd015-pool-bots.mjs'],
  ['stxer-ccd015-pool-costs.mjs'],
  ['stxer-ccd015-pool-low-p.mjs'],
  ['stxer-ccd015-ccip028-negatives.mjs'],
  ['stxer-ccd015-dao-recall-stx.mjs'],
  ['stxer-ccd016-window-restart.mjs'],
  ['stxer-ccd016-router-stale.mjs'],
  ['stxer-ccd016-sweep.mjs'],
  ['stxer-ccd016-zest-leg.mjs'],
  ['stxer-ccd016-v2-coverage.js'],
  ['stxer-ccd016-v2-happy-path.js'],
  ['stxer-ccd016-v2-parked.js'],
  ['stxer-ccd016-v2-clock-keyless.js'],
  ['stxer-ccd016-v2-fixes.js'],
  ['stxer-ccd016-v2-pyth-fee.js'],
  ['stxer-ccd016-v2-maker-spread.js'],
  ['stxer-ccd016-v2-negatives.mjs'],
  ['stxer-ccd016-v2-emergency.cjs'],
  ['stxer-ccd016-v2-emergency.cjs', '--native'],
];
const filters = process.argv.slice(2);
const runs = RUNS.filter(([f]) => !filters.length || filters.some((x) => f.includes(x)));
const PARALLEL = Number(process.env.SIM_PARALLEL || 2);
// node / API hiccups (rate limits, a tip block not indexed yet): rerun the script
const TRANSIENT = /failed to get block info|HTTP (429|5\d\d)|fetch failed|ECONNRESET|ETIMEDOUT|socket hang up/;
fs.mkdirSync(LOGS, { recursive: true });

// the last summary line each script prints
const SUMMARY = /^(PASS \d+\/\d+|\d+\/\d+ checks (green|passed))/m;
async function run(entry) {
  for (let attempt = 1; ; attempt++) {
    const r = await runOnce(entry, attempt);
    if (r.code === 0 || !r.transient || attempt >= 3) return r;
    await new Promise((ok) => setTimeout(ok, 30_000));
  }
}
function runOnce([file, ...args], attempt) {
  const name = [file.replace(/\.(m|c)?js$/, ''), ...args.map((a) => a.replace(/^--/, ''))].join('-');
  const log = fs.createWriteStream(path.join(LOGS, `${name}.log`));
  return new Promise((done) => {
    const child = spawn(process.execPath, [path.join(DIR, file), ...args], { cwd: path.dirname(DIR) });
    let out = '';
    for (const s of [child.stdout, child.stderr]) s.on('data', (d) => { out += d; log.write(d); });
    child.on('close', (code) => {
      log.end();
      const lines = out.split('\n').filter((l) => SUMMARY.test(l));
      const summary = (lines.at(-1) || (code ? 'no summary (see log)' : '')).replace(/:? ?https:\/\/\S+/g, '').replace(/; report .*/, '').trim();
      const transient = code !== 0 && TRANSIENT.test(out);
      const retry = transient && attempt < 3;
      console.log(`${code === 0 ? 'ok  ' : retry ? 'retry' : 'FAIL'} ${name.padEnd(44)} ${retry ? `transient: ${out.match(TRANSIENT)[0]}` : summary}`);
      done({ name, code, transient });
    });
  });
}
const queue = [...runs], results = [];
await Promise.all(Array.from({ length: Math.min(PARALLEL, queue.length) }, async () => {
  while (queue.length) results.push(await run(queue.shift()));
}));
const failed = results.filter((r) => r.code !== 0);
console.log(`\n${results.length - failed.length}/${results.length} simulations passed; logs in ${path.relative(process.cwd(), LOGS)}/`);
process.exitCode = failed.length ? 1 : 0;
