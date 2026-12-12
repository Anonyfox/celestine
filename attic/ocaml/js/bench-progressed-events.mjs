// Run from any directory after building the rewrite. Optional --before DIR compares bundles
// with a saved copy of the complete previous rewrite dist, without switching branches.
import assert from 'node:assert/strict';
import { execFileSync, spawn } from 'node:child_process';
import { join, resolve } from 'node:path';
import { createInterface } from 'node:readline';
import { fileURLToPath, pathToFileURL } from 'node:url';
import * as E from 'celestine/events';
import * as P from 'celestine/ephemeris';
import { toTT } from 'celestine/time';
import { size } from './size-event-timing.mjs';
import { withMainBuild } from './main-build.mjs';

const root = fileURLToPath(new URL('../..', import.meta.url));
const dirArg = process.argv.indexOf('--before');
const before = dirArg < 0 ? null : resolve(process.argv[dirArg + 1]);
const exe = 'ocaml/bench/progressed_event_bench.exe';
execFileSync('dune', ['build', exe], { cwd: root });
const previousEvents = before && await import(pathToFileURL(join(before, 'events.js')));
const worker = spawn(join(root, '_build/default', exe), { cwd: root });
const reader = createInterface({ input: worker.stdout })[Symbol.asyncIterator]();
const median = (xs) => {
  const s = xs.toSorted((a, b) => a - b);
  return (s[2] + s[3]) / 2;
};
function comparePrevious(previous, current) {
  const values = [[], []];
  const fns = [previous, current];
  function batch(k, n) {
    let count = 0;
    const start = performance.now();
    for (let i = 0; i < n; i++) count += fns[k]().length;
    return [performance.now() - start, count];
  }
  const expected = current().length;
  let n = 1;
  while (Math.min(batch(0, n)[0], batch(1, n)[0]) < 12) n *= 2;
  for (let round = 0; round < 6; round++) {
    for (const k of round % 2 ? [1, 0] : [0, 1]) {
      const [elapsed, count] = batch(k, n);
      assert.equal(count, expected * n);
      values[k].push(elapsed / n);
    }
  }
  return values.map(median);
}
async function measure(key, main, rewrite, expectSameTiming = true) {
  const values = [main(), rewrite()];
  assert.equal(values[0].length, values[1].length, key);
  const targetDeltas = values[0].map((e, i) => Math.abs(e.targetUT - values[1][i].targetUT));
  const result = values.map((rows) => rows.reduce((s, e) => s + e.value, 0));
  const lanes = [main, rewrite, null],
    n = [1, 1, 1],
    samples = [[], [], []];
  async function trial(k, n) {
    if (k === 2) {
      worker.stdin.write(key + ' ' + n + '\n');
      const reply = await reader.next();
      assert.ok(!reply.done, key + ' native worker');
      return reply.value.split(' ').map(Number);
    }
    let count = 0,
      sum = 0,
      t = performance.now();
    for (let i = 0; i < n; i++) {
      const rows = lanes[k]();
      count += rows.length;
      for (const h of rows) sum += h.value;
    }
    return [performance.now() - t, count, sum];
  }
  for (let k = 0; k < 3; k++) while ((await trial(k, n[k]))[0] < 14) n[k] *= 2;
  for (const order of [
    [0, 1, 2],
    [2, 1, 0],
    [1, 2, 0],
    [0, 2, 1],
    [2, 0, 1],
    [1, 0, 2],
  ])
    for (const k of order) {
      const [elapsed, hits, sum] = await trial(k, n[k]);
      assert.equal(hits, n[k] * values[0].length, key);
      assert.ok(Math.abs(sum / n[k] - result[Math.min(k, 1)]) < 2e-6, key + ' native/JS checksum');
      samples[k].push(elapsed / n[k]);
    }
  return {
    key,
    hits: values[0].length,
    ms: samples.map(median),
    ...(expectSameTiming ? { mainRewriteMaxTargetDays: Math.max(0, ...targetDeltas) } : {}),
  };
}
try {
  await withMainBuild(async (dir, sha) => {
    const load = (m) => import(pathToFileURL(join(dir, 'dist', m, 'index.js')));
    const [main, eph, progress, time, retro, transits] = await Promise.all(
      ['events', 'ephemeris', 'progressions', 'time', 'retrograde', 'transits'].map(load),
    );
    const timings = [],
      estimates = [],
      previousRewriteComparisons = [];
    const date2000 = 2451545, date1990 = 2447893.5;
    const methods = {
      Secondary: ['secondary', 1],
      Minor: ['minor', 27.321582],
      Tertiary: ['tertiary', 12],
      SolarArc: ['solar-arc', 1],
    };
    for (const [key, birth, m, body, years] of [
      ['returns-2000', date2000, 'Secondary', 'Moon', 85],
      ['returns-1990', date1990, 'Secondary', 'Moon', 85],
      ['moving-sextile', date2000, 'Secondary', 'Mercury', 90],
      ['moon-ingresses', date2000, 'Secondary', 'Moon', 85],
      ['moon-phases', date2000, 'Secondary', 'Moon', 85],
      ['tertiary-phases', date2000, 'Tertiary', 'Moon', 8],
      ['mercury-ingresses', date2000, 'Minor', 'Mercury', 8],
      ['solar-arc-ingresses', date2000, 'SolarArc', 'Mars', 85],
    ]) {
      const [old, rate] = methods[m];
      const start = birth + 1,
        end = birth + 365.25 * years;
      const ret = key.startsWith('returns'),
        phase = key.endsWith('-phases');
      const current = () => {
        let rows;
        if (key === 'moving-sextile') {
          rows = E.findProgressedAspectTimes(
            m,
            birth,
            { moving: 'Mercury', target: 'Saturn', aspect: 60 },
            { start, end },
          );
        } else if (ret) {
          const longitude = P.getMoonPosition(toTT(birth)).longitude;
          rows = E.findProgressedAspectTimes(
            m,
            birth,
            { moving: 'Moon', target: { longitude }, aspect: 0 },
            { start, end },
          );
        } else
          rows = phase
            ? E.findProgressedLunarPhases(m, birth, { start, end })
            : E.findProgressedSignIngresses(m, birth, body, { start, end });
        return rows.map(({ targetUT, symbolicTT }) => ({ targetUT, value: symbolicTT - birth }));
      };
      const prior = () => {
        const bounds = [start, end].map((t) => time.toTT(progress.getProgressedJD(birth, t, old)));
        let hits;
        if (key === 'moving-sextile')
          hits = main.findAspectTimes('Mercury', 'Saturn', ...bounds, { angles: [60] });
        else if (ret)
          hits = main.findAspectTimes(
            'Moon',
            eph.getMoonPosition(time.toTT(birth)).longitude,
            ...bounds,
            { angles: [0] },
          );
        else if (phase) hits = main.findLunarPhases(...bounds);
        else if (m === 'SolarArc') {
          const jd = time.toTT(birth);
          const shift = eph.getSunPosition(jd).longitude - eph.getMarsPosition(jd).longitude;
          hits = main.findAspectTimes('Sun', shift, ...bounds, {
            angles: [0, 30, 60, 90, 120, 150, 180],
          });
        } else hits = main.findSignIngresses(body, ...bounds);
        return hits
          .filter((e) => e.jd < bounds[1])
          .map((e) => ({
            targetUT: birth + ((e.jdUT - birth) * 365.25) / rate,
            value: e.jd - birth,
          }));
      };
      timings.push(await measure(key, prior, current));
      if (previousEvents && (key === 'moving-sextile' || key === 'returns-2000')) {
        const query = key === 'moving-sextile'
          ? { moving: 'Mercury', target: 'Saturn', aspect: 60 }
          : { moving: 'Moon', target: { longitude: P.getMoonPosition(toTT(birth)).longitude }, aspect: 0 };
        const lane = (events) => () => events.findProgressedAspectTimes(m, birth, query, { start, end });
        previousRewriteComparisons.push({
          key, previousAndCurrentMs: comparePrevious(lane(previousEvents), lane(E)),
        });
      }
      if (ret) {
        const exact = current().map((r) => (r.targetUT - birth) / 365.25);
        const estimate = progress.getMoonReturnAges();
        estimates.push({
          key,
          exactAges: exact,
          meanMotionAges: estimate,
          meanMotionMinusExactTargetDays: exact.map((y, i) => (estimate[i] - y) * 365.25),
        });
      }
      if (key === 'moon-ingresses') {
        const angles = progress.calculateMoonSignTransits(birth, years).slice(1);
        const actual = current();
        assert.deepEqual(
          angles.map((v) => v.signIndex),
          E.findProgressedSignIngresses(m, birth, body, { start, end }).map((h) => h.sign),
        );
        estimates.push({
          key,
          estimatedCount: angles.length,
          exactCount: actual.length,
          maxAbsMeanMotionMinusExactTargetDays: Math.max(
            ...angles
              .slice(0, actual.length)
              .map((v, i) => Math.abs(birth + 365.25 * v.entryAge - actual[i].targetUT)),
          ),
        });
      }
    }
    const at = 2460414.5,
      lo = 2460340,
      hi = 2460500;
    const mp = transits.findRetrogradePeriods('Mercury', lo, hi)[0];
    const rp = E.findRetrogradePeriods('Mercury', { start: lo, end: hi })[0];
    assert.ok(mp && rp && mp.stationRetroJD < at && rp.begins.jd < at);
    for (const key of ['retrograde-period', 'retrograde-body']) {
      const lane = (api, p) => () => {
        const r = api.getRetrogradeProgress(key === 'retrograde-period' ? p : 'Mercury', at);
        assert.equal(r.phase, 'retrograde');
        return [{ targetUT: at, value: r.percentDone }];
      };
      timings.push(await measure(key, lane(retro, mp), lane(E, rp), false));
    }
    const bytes = {};
    for (const name of [
      '*',
      'findProgressedAspectTimes',
      'findLunarPhases',
      'findProgressedSignIngresses',
      'findProgressedLunarPhases',
      'getRetrogradeProgress',
    ]) {
      bytes[name] = { rewrite: await size(name, 'celestine/events') };
      if (before && ['*', 'findProgressedAspectTimes', 'findLunarPhases'].includes(name))
        bytes[name].before = await size(name, join(before, 'events.js'));
      if (name === '*') bytes[name].main = await size(name, join(dir, 'dist/events/index.js'));
      if (name === 'findLunarPhases')
        bytes[name].main = await size(name, join(dir, 'dist/events/index.js'));
      if (name === 'getRetrogradeProgress')
        bytes[name].main = await size(name, join(dir, 'dist/retrograde/index.js'));
    }
    console.log(
      JSON.stringify(
        {
          node: process.version,
          main: sha,
          units: 'ms/query; main exact composition, rewrite JS, native',
          timings,
          estimates,
          previousRewriteComparisons,
          bytes,
        },
        null,
        2,
      ),
    );
  });
} finally {
  worker.stdin.end();
  worker.kill();
}
