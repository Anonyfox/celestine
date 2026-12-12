import { execFileSync, spawn } from 'node:child_process';
import { createInterface } from 'node:readline';
import { pathToFileURL, fileURLToPath } from 'node:url';
import { join } from 'node:path';
import assert from 'node:assert/strict';
import * as zodiac from 'celestine/zodiac';
import { withMainBuild } from './main-build.mjs';
const main = await withMainBuild((dir, sha) => {
  console.log('main', sha);
  return import(pathToFileURL(join(dir, 'dist/zodiac/index.js')));
});
const root = fileURLToPath(new URL('../..', import.meta.url));
execFileSync('dune', ['build', 'ocaml/bench/zodiac_bench.exe'], { cwd: root });
const worker = spawn('_build/default/ocaml/bench/zodiac_bench.exe', [], { cwd: root });
const lines = createInterface({ input: worker.stdout })[Symbol.asyncIterator]();
const xs = Array.from({ length: 4096 }, (_, i) => (((i * 3571) % 65536) - 32768) / 32);
const n = 262144,
  samples = [[], [], []];
let reference;
try {
  for (let r = 0; r < 13; r++)
    for (let j = 0; j < 3; j++) {
      const k = (j + r) % 3;
      let time,
        sum = 0;
      if (k === 2) {
        worker.stdin.write(n + '\n');
        [time, sum] = (await lines.next()).value.split(' ').map(Number);
      } else {
        const f = (k ? zodiac : main).eclipticToZodiac;
        const start = performance.now();
        for (let i = 0; i < n; i++) {
          const p = f(xs[i & 4095]);
          const t = p.formatted;
          sum += p.sign + p.second + t.length + t.charCodeAt(0) + t.charCodeAt(t.length - 1);
        }
        time = ((performance.now() - start) * 1e6) / n;
      }
      reference ??= sum;
      assert.equal(sum, reference);
      if (r) samples[k].push(time);
    }
  console.log(
    process.version,
    'full zodiac placement ns/main/rewrite/native',
    ...samples.map((a) => {
      a.sort((x, y) => x - y);
      return ((a[5] + a[6]) / 2).toFixed(2);
    }),
  );
} finally {
  worker.stdin.end();
  worker.kill();
}
