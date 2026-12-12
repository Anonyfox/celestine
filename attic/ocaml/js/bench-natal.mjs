import { execFileSync, spawn } from 'node:child_process';
import { createInterface } from 'node:readline';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { join } from 'node:path';
import assert from 'node:assert/strict';
import { calculateChart } from 'celestine/chart';
import { withMainBuild } from './main-build.mjs';
const main = await withMainBuild((dir, sha) => {
  console.log('main', sha);
  return import(pathToFileURL(join(dir, 'dist/chart/index.js')));
});
const root = fileURLToPath(new URL('../..', import.meta.url));
execFileSync('dune', ['build', 'ocaml/bench/natal_bench.exe'], { cwd: root });
const historical = process.argv.includes('--historical');
const w = spawn('_build/default/ocaml/bench/natal_bench.exe', historical ? ['--historical'] : [], {
    cwd: root,
  }),
  lines = createInterface({ input: w.stdout })[Symbol.asyncIterator]();
const births = Array.from({ length: 64 }, (_, i) => ({
  year: (historical ? 1816 : 1950) + i,
  month: 1 + (i % 12),
  day: 1 + (i % 28),
  hour: i % 24,
  minute: 17,
  second: 23,
  timezone: 0,
  latitude: ((i * 37) % 121) - 60,
  longitude: ((i * 67) % 341) - 170,
}));
try {
  const samples = [[], [], []],
    sums = [],
    n = 256;
  for (let r = 0; r < 13; r++)
    for (let j = 0; j < 3; j++) {
      const k = (r + j) % 3;
      let us,
        sum = 0;
      if (k === 2) {
        w.stdin.write(n + '\n');
        [us, sum] = (await lines.next()).value.split(' ').map(Number);
      } else {
        const f = k ? calculateChart : main.calculateChart,
          t = performance.now();
        for (let i = 0; i < n; i++) {
          const c = f(births[i & 63]);
          sum += c.planets[0].longitude + c.aspects.count + c.patterns.length;
        }
        us = ((performance.now() - t) * 1000) / n;
      }
      assert.ok(Number.isFinite(sum));
      sums[k] ??= sum;
      assert.equal(sums[k], sum);
      if (r) samples[k].push(us);
    }
  assert.ok(Math.abs(sums[1] - sums[2]) < 1e-6);
  console.log(
    process.version,
    historical ? '1816–1879' : '1950–2013',
    'full default chart median µs, main / rewrite / native',
    ...samples.map((xs) => {
      xs.sort((a, b) => a - b);
      return ((xs[5] + xs[6]) / 2).toFixed(2);
    }),
  );
} finally {
  w.stdin.end();
  w.kill();
}
