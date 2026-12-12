import { execFileSync, spawn } from 'node:child_process';
import { createInterface } from 'node:readline';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { join } from 'node:path';
import assert from 'node:assert/strict';
import * as rewrite from 'celestine/aspects';
import { withMainBuild } from './main-build.mjs';
const main = await withMainBuild((dir, sha) => {
  console.log('main', sha);
  return import(pathToFileURL(join(dir, 'dist/aspects/index.js')));
});
const root = fileURLToPath(new URL('../..', import.meta.url));
execFileSync('dune', ['build', 'ocaml/bench/aspects_bench.exe'], { cwd: root });
const w = spawn('_build/default/ocaml/bench/aspects_bench.exe', [], { cwd: root });
const reader = createInterface({ input: w.stdout })[Symbol.asyncIterator]();
const sites = Array.from({ length: 32 }, (_, e) =>
  Array.from({ length: 21 }, (_, i) => ({
    name: String(i),
    longitude: (i * 137 + e * (i + 3) + 0.37 * (i * i)) % 360,
    longitudeSpeed: (i % 5) - 2,
  })),
);
// Main stops at the first opposition at a trine vertex. The rewrite examines
// every tail. Verify that only those additional Kites differ before timing.
const key = (p) => JSON.stringify([p.type, ...p.bodies.slice().sort()]);
for (const bs of sites) {
  const old = main.findPatterns(main.findAllAspects(bs)),
    next = rewrite.findPatterns(rewrite.findAllAspects(bs));
  const os = new Set(old.map(key)),
    ns = new Set(next.map(key));
  for (const k of os) assert.ok(ns.has(k));
  for (const p of next) if (!os.has(key(p))) assert.equal(p.type, 'Kite');
}
const sum = (xs) => xs.reduce((s, x) => s + x.deviation + x.strength, 0);
const count = (xs) => xs.reduce((s, x) => s + x.aspects.length, 0);
const ops = { pairs: [], patterns: [], combined: [] };
for (const m of [main, rewrite]) {
  const rings = sites.map((bs) => m.findAllAspects(bs));
  ops.pairs.push((i) => sum(m.findAllAspects(sites[i])));
  ops.patterns.push((i) => count(m.findPatterns(rings[i])));
  ops.combined.push((i) => {
    const a = m.findAllAspects(sites[i]);
    return sum(a) + count(m.findPatterns(a));
  });
}
try {
  for (const [mode, fs] of Object.entries(ops)) {
    async function sample(k, n) {
      if (k === 2) {
        w.stdin.write(mode + ' ' + n + '\n');
        return (await reader.next()).value.split(' ').map(Number);
      }
      let sum = 0;
      const f = fs[k],
        a = performance.now();
      for (let i = 0; i < n; i++) sum += f(i % 32);
      return [performance.now() - a, sum];
    }
    const n = 512;
    const sums = await Promise.all([0, 1, 2].map((k) => sample(k, 32)));
    if (mode === 'pairs') assert.ok(Math.abs(sums[0][1] - sums[1][1]) < 0.005);
    assert.ok(Math.abs(sums[1][1] - sums[2][1]) < 1e-6);
    const rounds = [[], [], []];
    for (let j = 0; j < 13; j++)
      for (const k of [
        [0, 1, 2],
        [2, 1, 0],
        [1, 2, 0],
        [0, 2, 1],
        [2, 0, 1],
        [1, 0, 2],
      ][j % 6]) {
        const [ms, s] = await sample(k, n);
        assert.ok(Math.abs(s / n - sums[k][1] / 32) < 1e-5);
        if (j) rounds[k].push((ms * 1000) / n);
      }
    console.log(
      process.version,
      mode,
      'median µs main/rewrite/native',
      ...rounds.map((xs) => {
        xs.sort((a, b) => a - b);
        return ((xs[5] + xs[6]) / 2).toFixed(3);
      }),
    );
  }
} finally {
  w.stdin.end();
  w.kill();
}
