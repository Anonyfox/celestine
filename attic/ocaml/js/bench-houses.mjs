import { execFileSync, spawn } from 'node:child_process';
import { createInterface } from 'node:readline';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { join } from 'node:path';
import assert from 'node:assert/strict';
import { getAllPositions, CelestialBody } from 'celestine/ephemeris';
import * as h from 'celestine/houses';
import { withMainBuild } from './main-build.mjs';
const root = fileURLToPath(new URL('../..', import.meta.url));
const [main, time] = await withMainBuild((dir, sha) => {
  console.log('main', sha);
  return Promise.all(
    ['houses', 'time'].map((m) => import(pathToFileURL(join(dir, 'dist', m, 'index.js')))),
  );
});
execFileSync('dune', ['build', 'ocaml/bench/houses_bench.exe'], { cwd: root });
const w = spawn('_build/default/ocaml/bench/houses_bench.exe', [], { cwd: root });
const reader = createInterface({ input: w.stdout })[Symbol.asyncIterator]();
const sites = Array.from({ length: 32 }, (_, i) => ({
  latitude: ((i * 37) % 121) - 60,
  longitude: ((i * 67) % 341) - 170,
}));
const dates = sites.map((_, i) => 2451545 + i * 17.25);
const positions = dates.map((ut) =>
  Array.from(
    getAllPositions(time.toTT(ut), Object.values(CelestialBody), { includeSpeed: false }).values(),
    (p) => p.longitude,
  ),
);
function legacy(i, all) {
  const ut = dates[i],
    site = sites[i],
    lst = time.greenwichMeanSiderealTime(ut) + site.longitude,
    t = (time.toTT(ut) - 2451545) / 36525;
  return all
    ? Object.values(main.calculateMultipleSystems(site, lst, t))
    : main.calculateHouses(site, lst, t, 'placidus');
}
const l = sites.map((_, i) => legacy(i, false).cusps.cusps),
  r = sites.map((s, i) => h.calculateHouses(dates[i], s));
const sum = (a) => a.reduce((s, p) => s + p, 0);
const ops = {
  placidus: [
    (i) => sum(legacy(i, false).cusps.cusps),
    (i) => sum(h.calculateHouses(dates[i], sites[i]).cusps),
  ],
  all: [
    (i) => legacy(i, true).reduce((a, d) => a + sum(d.cusps.cusps), 0),
    (i) => h.calculateMultipleSystems(dates[i], sites[i]).reduce((a, d) => a + sum(d.cusps), 0),
  ],
  place21: [
    (i) => positions[i].reduce((a, p) => a + main.getHousePosition(p, l[i]), 0),
    (i) => positions[i].reduce((a, p) => a + h.getHousePosition(r[i], p), 0),
  ],
};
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
    const n = mode === 'place21' ? 32768 : 4096;
    const sums = await Promise.all([0, 1, 2].map((k) => sample(k, 32)));
    assert.ok(Math.abs(sums[0][1] - sums[1][1]) < 0.005);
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
