import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { withMainBuild } from './main-build.mjs';

const [firstDist, finalDist, firstWorker, finalWorker] = process.argv.slice(2);
if (!finalWorker) throw Error('Expected FIRST_DIST FINAL_DIST FIRST_WORKER FINAL_WORKER');
const builds = await Promise.all(
  [firstDist, finalDist].map((p) => import(pathToFileURL(resolve(p, 'events.js')))),
);
const start = 2459921.5,
  site = { latitude: 51.4779, longitude: -0.0015 };
const median = (xs) => {
  const s = xs.toSorted((a, b) => a - b);
  return (s[(s.length - 1) >> 1] + s[s.length >> 1]) / 2;
};

// Main provides geocentric positions. Use an explicit six-hour scan with a
// bracketed minimum as a control for the annual geocentric query.
function mainApproaches(main, days, start, first = 'Moon', second = 'Mars') {
  const rad = Math.PI / 180;
  const angle = (t) => {
    const a = main['get' + first + 'Position'](t, { includeSpeed: false }),
      b = main['get' + second + 'Position'](t, { includeSpeed: false });
    const p = a.latitude * rad,
      q = b.latitude * rad,
      d = (a.longitude - b.longitude) * rad;
    return Math.atan2(
      Math.hypot(
        Math.cos(q) * Math.sin(d),
        Math.cos(p) * Math.sin(q) - Math.sin(p) * Math.cos(q) * Math.cos(d),
      ),
      Math.sin(p) * Math.sin(q) + Math.cos(p) * Math.cos(q) * Math.cos(d),
    );
  };
  let n = 0,
    left = angle(start - 0.5),
    middle = angle(start - 0.25);
  for (let t = start; t <= start + days + 0.25; t += 0.25) {
    const right = angle(t);
    if (middle < left && middle < right) {
      let a = t - 0.5,
        b = t;
      for (let j = 0; j < 35; j++) {
        const x = a + (b - a) / 3,
          y = b - (b - a) / 3;
        if (angle(x) < angle(y)) b = y;
        else a = x;
      }
      const m = (a + b) / 2;
      if (m >= start && m < start + days) n++;
    }
    left = middle;
    middle = right;
  }
  return n;
}
await withMainBuild(async (dir, sha) => {
  const main = await import(pathToFileURL(join(dir, 'dist/ephemeris/index.js')));
  console.log(
    process.version,
    sha.slice(0, 12),
    'median ms; main geometry control, first JS, final JS, first native, final native',
  );
  for (const [op, days] of [
    ['giants', 300],
    ['contacts', 1],
    ['contacts', 365],
    ['geo', 365],
    ['local', 365],
  ]) {
    if (process.argv.includes('--giants') && op !== 'giants') continue;
    const giant = op === 'giants';
    const from = giant ? 2444574.5005924073 : start;
    const pair = giant ? ['Jupiter', 'Saturn'] : ['Moon', 'Mars'];
    const js = builds.map(
      (api) => () =>
        op === 'contacts'
          ? api.findLunarOccultations('Mars', site, start, start + days).length
          : api.findClosestApproaches(
              ...pair,
              from,
              from + days,
              op === 'local' ? site : undefined,
            ).length,
    );
    const count = js[1](),
      repeat = days === 1 ? 32 : 1;
    const time = (fn) => () => {
      const t = performance.now();
      for (let i = 0; i < repeat; i++) assert.equal(fn(), count);
      return (performance.now() - t) / repeat;
    };
    const lanes = [
      ...js.map(time),
      ...[firstWorker, finalWorker].map((path) => () => {
        const [elapsed, n] = execFileSync(resolve(path), {
          input: op + ' ' + days + ' ' + repeat + '\n',
          encoding: 'utf8',
        })
          .trim()
          .split(' ')
          .map(Number);
        assert.equal(n, count);
        return elapsed;
      }),
    ];
    if (op === 'geo' || giant) lanes.unshift(time(() => mainApproaches(main, days, from, ...pair)));
    const times = lanes.map(() => []);
    for (const lane of lanes) lane();
    for (let r = 0; r < 2 * lanes.length; r++)
      for (let j = 0; j < lanes.length; j++) {
        const i = (r + (r < lanes.length ? j : lanes.length - j)) % lanes.length;
        times[i].push(lanes[i]());
      }
    console.log(
      op,
      days,
      count,
      ...(op === 'geo' || giant ? [] : ['—']),
      ...times.map((v) => median(v).toFixed(3)),
    );
  }
});
