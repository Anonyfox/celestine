import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { performance } from 'node:perf_hooks';
import { withMainBuild } from './main-build.mjs';
import * as current from './dist/events.js';

// Arguments are a preserved prior dist/events.js and optionally two release
// longitude_bench executables (previous and current). Run each Node major separately.
const compareMain = process.argv.includes('--main-ingresses');
const [previous, ...native] = process.argv
  .slice(2)
  .filter((x) => x !== '--main-ingresses');
const prior = await import(pathToFileURL(resolve(previous)));
const start = 2460310.5;
const cases = {
  sun: ['Sun', [0], 3652.5],
  ingresses: ['Sun', Array.from({ length: 12 }, (_, i) => 30 * i), 365.25],
  empty: ['TrueNorthNode', [180], 180],
  reversals: ['TrueNorthNode', [0, 15, 180], 3652.5],
};
const seconds = 86400;
const fixtures = JSON.parse(
  readFileSync(
    new URL(
      '../../src/events/__fixtures__/horizons-events.json',
      import.meta.url,
    ),
  ),
);
for (const nutation of [false, true]) {
  const errors = [],
    changes = [];
  for (const row of fixtures.filter(
    (r) => r.body === 'Sun' && ['season', 'ingress'].includes(r.kind),
  )) {
    const ref = nutation ? row.jd : row.jdMean;
    if (ref === undefined || (nutation && row.frame !== 'true')) continue;
    const out = current.findCrossings(
      'Sun',
      [row.angle],
      ref - 0.5,
      ref + 0.5,
      { includeNutation: nutation },
    );
    assert.equal(out.length, 1);
    const old = prior.findCrossings('Sun', [row.angle], ref - 0.5, ref + 0.5, {
      includeNutation: nutation,
    });
    assert.equal(old.length, 1);
    changes.push(Math.abs(out[0].jd - old[0].jd) * seconds);
    errors.push(Math.abs(out[0].jd - ref) * seconds);
  }
  console.log(
    'Horizons',
    nutation ? 'true' : 'mean',
    errors.length,
    'max/rms seconds',
    Math.max(...errors),
    Math.sqrt(errors.reduce((s, e) => s + e * e, 0) / errors.length),
    'max search change s',
    Math.max(...changes),
  );
}
const median = (xs) => xs.sort((a, b) => a - b)[Math.floor(xs.length / 2)];
for (const [mode, [body, angles, days]] of Object.entries(cases)) {
  const query = (lib) => lib.findCrossings(body, angles, start, start + days);
  const a = query(prior),
    b = query(current);
  assert.deepEqual(
    a.map((e) => [e.target, e.retrograde]),
    b.map((e) => [e.target, e.retrograde]),
  );
  const delta = Math.max(
    0,
    ...a.map((e, i) => Math.abs(e.jd - b[i].jd) * seconds),
  );
  const runners = [prior, current].map((lib) => (n) => {
    const t = performance.now();
    let hits = 0;
    for (let i = 0; i < n; i++) hits += query(lib).length;
    const elapsed = (performance.now() - t) / 1000;
    assert.equal(hits, n * b.length);
    return elapsed;
  });
  for (const exe of native)
    runners.push((n) => {
      const [elapsed, hits] = execFileSync(resolve(exe), {
        input: mode + ' ' + n + '\n',
        encoding: 'utf8',
      })
        .trim()
        .split(' ')
        .map(Number);
      assert.equal(hits, n * b.length);
      return elapsed;
    });
  const counts = runners.map((run) => {
    let n = 1;
    while (run(n) < 0.035 && n < 1000000) n *= 2;
    return n;
  });
  const samples = runners.map(() => []);
  for (let pass = 0; pass < 9; pass++)
    for (let i = 0; i < runners.length; i++) {
      const j = (i + pass) % runners.length;
      samples[j].push((runners[j](counts[j]) * 1e6) / counts[j]);
    }
  console.log(
    mode,
    b.length,
    'max shift s',
    delta,
    'median us',
    samples.map((x) => median(x).toFixed(3)).join(' '),
  );
}

// Exercise non-grid starts and both ends of the screened domain. Targets
// include the seam, its equivalent labels and interior ephemeris longitudes.
const { getPosition } = await import('./dist/ephemeris.js');
let comparisons = 0,
  events = 0,
  worst = 0;
for (const start of [
  2378496.875, 2378497, 2401832.12345, 2451545.314159, 2524081.75, 2524466.125,
]) {
  for (const body of [
    'Sun',
    'NorthNode',
    'SouthNode',
    'TrueNorthNode',
    'TrueSouthNode',
    'Lilith',
    'TrueLilith',
  ]) {
    for (const includeNutation of [false, true]) {
      const options = { includeNutation };
      const targets = [
        0,
        -360,
        360,
        ...[0, 64, 128, 341.75].map(
          (h) => getPosition(body, start + h, options).longitude,
        ),
      ];
      const args = [body, targets, start, start + 512, options];
      const a = prior.findCrossings(...args),
        b = current.findCrossings(...args);
      assert.deepEqual(
        a.map((e) => [e.target, e.retrograde]),
        b.map((e) => [e.target, e.retrograde]),
      );
      for (let i = 0; i < a.length; i++)
        worst = Math.max(worst, Math.abs(a[i].jd - b[i].jd) * seconds);
      comparisons++;
      events += b.length;
    }
  }
}
assert.ok(worst < 0.0001);
console.log(
  'differential windows/events/max seconds',
  comparisons,
  events,
  worst,
);

if (compareMain)
  await withMainBuild(async (dir, sha) => {
    const main = await import(
      pathToFileURL(resolve(dir, 'dist/events/index.js'))
    );
    const samples = [[], [], []];
    const libs = [main, prior, current];
    for (let pass = -1; pass < 9; pass++)
      for (let i = 0; i < 3; i++) {
        const j = (i + pass + 3) % 3;
        const run = () =>
          libs[j].findSignIngresses('Sun', start, start + 365.25).length;
        const t = performance.now();
        let hits = 0;
        for (let k = 0; k < 200; k++) hits += run();
        const us = (performance.now() - t) * 5;
        assert.equal(hits, 2400);
        if (pass >= 0) samples[j].push(us);
      }
    console.log(
      'annual public findSignIngresses',
      sha.slice(0, 12),
      'main/prior/current us',
      samples.map((s) => median(s).toFixed(3)).join(' '),
    );
  });
