import assert from 'node:assert/strict';
import { spawn, execFileSync } from 'node:child_process';
import { createInterface } from 'node:readline';
import { join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { build } from 'esbuild';
import { gzipSync } from 'fflate';
import { calculateProgression, prepareProgression } from 'celestine/progressions';
import { toJulianDate } from 'celestine/time';
import { withMainBuild } from './main-build.mjs';
const root = fileURLToPath(new URL('../..', import.meta.url));
execFileSync('dune', ['build', 'ocaml/bench/progression_bench.exe'], { cwd: root });
const worker = spawn(join(root, '_build/default/ocaml/bench/progression_bench.exe'));
const reader = createInterface({ input: worker.stdout })[Symbol.asyncIterator]();
const site = { latitude: 48, longitude: 10 };
const date = (year) => ({ year, month: 1, day: 1, hour: 12, minute: 0, second: 0, timezone: 0 });
const birth = { ...date(2000), ...site };
const dates = Array.from({ length: 64 }, (_, i) => date(2001 + i));
const uts = dates.map((d) => toJulianDate(d));
try {
  await withMainBuild(async (dir, sha) => {
    const path = join(dir, 'dist/progressions/index.js'),
      main = await import(pathToFileURL(path));
    console.log(
      process.version,
      sha.slice(0, 12),
      'median microseconds/chart: main, rewrite, native, prepared JS, prepared native',
    );
    for (const [m, type] of [
      ['Secondary', 'secondary'],
      ['Minor', 'minor'],
      ['Tertiary', 'tertiary'],
      ['SolarArc', 'solar-arc'],
    ]) {
      const n = 64,
        opts = { method: m, bodies: ['Sun', 'Moon', 'Mercury', 'Venus', 'Mars', 'Jupiter', 'Saturn'] },
        cfg = {
          type,
          angleMethod: 'solar-arc',
          includeProgressedAspects: true,
          includeSolarArc: false,
        };
      const prepared = prepareProgression(2451545, site, opts);
      const lanes = [
        (i) => main.calculateProgression(birth, dates[i], cfg).planets[1].longitude,
        (i) => calculateProgression(2451545, uts[i], site, opts).planets[1].position.longitude,
        null,
        (i) => prepared(uts[i]).planets[1].position.longitude,
      ];
      const samples = [[], [], [], [], []],
        sums = [];
      for (let round = 0; round < 11; round++)
        for (let j = 0; j < 5; j++) {
          const k = (round + (round % 2 ? j : 5 - j)) % 5;
          let us,
            sum = 0;
          if (k === 2 || k === 4) {
            worker.stdin.write(m + ' ' + n + ' ' + (k === 4 ? 'prepared' : 'single') + '\n');
            [us, sum] = (await reader.next()).value.split(' ').map(Number);
          } else {
            const start = performance.now();
            for (let i = 0; i < n; i++) sum += lanes[k](i);
            us = ((performance.now() - start) * 1000) / n;
          }
          assert.ok(Number.isFinite(sum));
          sums[k] ??= sum;
          assert.equal(sums[k], sum);
          if (round) samples[k].push(us);
        }
      assert.ok(Math.abs(sums[2] - sums[1]) < 1e-6);
      assert.equal(sums[1], sums[3]);
      assert.equal(sums[2], sums[4]);
      console.log(
        m,
        ...samples.map((xs) => {
          xs.sort((a, b) => a - b);
          return ((xs[4] + xs[5]) / 2).toFixed(2);
        }),
      );
    }
    for (const name of ['*', 'calculateProgression']) {
      const out = [];
      for (const entry of [path, 'celestine/progressions']) {
        const b = (
          await build({
            stdin: {
              contents: `export ${name === '*' ? '*' : '{' + name + '}'} from ${JSON.stringify(entry)}`,
              resolveDir: join(root, 'ocaml/js'),
            },
            bundle: true,
            minify: true,
            write: false,
            platform: 'neutral',
            format: 'esm',
            logLevel: 'silent',
          })
        ).outputFiles[0].contents;
        out.push(b.length, gzipSync(b, { level: 9, mtime: 0 }).length);
      }
      console.log(name, 'main min/gzip, rewrite min/gzip', ...out);
    }
  });
} finally {
  worker.stdin.end();
  worker.kill();
}
