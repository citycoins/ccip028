import {afterEach} from 'vitest';
import {appendFileSync, mkdirSync, writeFileSync} from 'node:fs';
import {basename} from 'node:path';
import type {Simnet} from '@stacks/clarinet-sdk';
let active: {sim: Simnet, suite: string} | undefined;
// files this run already wrote: the first write replaces a report left by an
// earlier run (stale line numbers once the source changes), later ones append
const written = new Set<string>();
// Write what this test covers to tests/.build/reports/<suite>/ when it ends
// (the simnet needs trackCoverage: true). Reporting only.
export function track(sim: Simnet, suite: string) { active = {sim, suite}; }
afterEach((context) => {
 if (!active) return;
 const {sim, suite} = active;
 const report = sim.collectReport(false, '');
 mkdirSync(`tests/.build/reports/${suite}`, {recursive:true});
 const out = `tests/.build/reports/${suite}/${basename(context.task.file.filepath)}.lcov`;
 if (written.has(out)) appendFileSync(out, report.coverage);
 else { writeFileSync(out, report.coverage); written.add(out); }
 active = undefined;
});
