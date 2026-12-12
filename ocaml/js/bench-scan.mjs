// The same Mercury 180-day windows as the root performance guard. Check each
// window independently before timing. Each workload rotates through each slot.
import assert from 'node:assert/strict';
import { spawn, execFileSync } from 'node:child_process';
import { createInterface } from 'node:readline';
import { join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { findStations } from 'celestine/events';
import { withMainBuild } from './main-build.mjs';
const main = await withMainBuild((dir, sha) => {
  console.log('main', sha);
  return import(pathToFileURL(join(dir, 'dist/transits/index.js')));
});
const root = fileURLToPath(new URL('../..', import.meta.url));
execFileSync('dune', ['build', 'ocaml/bench/scan_bench.exe'], { cwd: root });
const worker = spawn('_build/default/ocaml/bench/scan_bench.exe', [], { cwd: root });
const lines = createInterface({ input: worker.stdout })[Symbol.asyncIterator]();
const fs = [main.findStationPoints, findStations];
for (let i = 0; i < 30; i++) {
  const a = 2451545 + i;
  const [l, r] = fs.map((f) => f('Mercury', a, a + 180));
  assert.equal(l.length, r.length);
  for (let j = 0; j < l.length; j++) assert.ok(Math.abs(l[j].jd - r[j].jd) < 1e-4);
}
async function sample(k, n) {
  if (k === 2) {
    worker.stdin.write(n + '\n');
    return (await lines.next()).value.split(' ').map(Number);
  }
  let sum = 0;
  const start = performance.now();
  for (let i = 0; i < n; i++) {
    const a = 2451545 + (i % 30);
    sum += fs[k]('Mercury', a, a + 180).length;
  }
  return [performance.now() - start, sum];
}
try {
  const n = 60,
    rounds = [[], [], []],
    expected = (await sample(0, n))[1];
  for (let k = 0; k < 3; k++) await sample(k, n);
  for (let i = 0; i < 12; i++)
    for (const k of [
      [0, 1, 2],
      [2, 1, 0],
      [1, 2, 0],
      [0, 2, 1],
      [2, 0, 1],
      [1, 0, 2],
    ][i % 6]) {
      const [ms, count] = await sample(k, n);
      assert.equal(count, expected);
      rounds[k].push(ms / n);
    }
  console.log(
    process.version,
    'Mercury 180 days median ms main/rewrite/native',
    rounds.map((r) => {
      r.sort((a, b) => a - b);
      return (r[5] + r[6]) / 2;
    }),
  );
} finally {
  worker.stdin.end();
  worker.kill();
}
