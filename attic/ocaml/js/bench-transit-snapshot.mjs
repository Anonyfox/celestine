import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { resolve, join } from 'node:path';
import { pathToFileURL } from 'node:url';
import { calculateChart, transitsAt } from 'celestine/chart';
import { withMainBuild } from './main-build.mjs';

const worker = resolve(process.argv[2]);
const natal = calculateChart({
  year: 2000,
  month: 1,
  day: 1,
  hour: 12,
  minute: 0,
  timezone: 0,
  latitude: 48,
  longitude: 2,
});
const n = 512;
await withMainBuild(async (dir, sha) => {
  const load = (mod) => import(pathToFileURL(join(dir, 'dist', mod, 'index.js')));
  const [main, chart, events] = await Promise.all(['transits', 'chart', 'events'].map(load));
  // Give main prepared fixed points/cusps. Sample each current planet just once
  // with its public transit detector and use its chart lookup for placements.
  const targets = events.chartToNatalPoints(natal);
  const cusps = natal.houses.cusps.map((c) => c.longitude);
  const lanes = [
    (tt) => {
      const moving = main.getTransitingBodies(tt);
      const aspects = main.detectAllTransits(targets, moving);
      const houses = moving.map((p) => chart.getHouseNumber(p.longitude, cusps));
      return moving[0].longitude + houses[0] + aspects.length;
    },
    (tt) => {
      const s = transitsAt(natal, tt);
      return s.moving[0].position.longitude + s.moving[0].house + s.aspects.length;
    },
  ];
  const samples = [[], [], []],
    checks = [];
  for (let r = 0; r < 13; r++)
    for (let j = 0; j < 3; j++) {
      const k = (r + j) % 3;
      let us,
        sum = 0;
      if (k === 2)
        [us, sum] = execFileSync(worker, { input: n + '\n', encoding: 'utf8' })
          .trim()
          .split(/\s+/)
          .map(Number);
      else {
        const start = performance.now();
        for (let i = 0; i < n; i++) sum += lanes[k](2459900 + (i & 63));
        us = ((performance.now() - start) * 1000) / n;
      }
      assert.ok(Number.isFinite(sum));
      checks[k] ??= sum;
      assert.equal(checks[k], sum);
      if (r) samples[k].push(us);
    }
  assert.ok(Math.abs(checks[1] - checks[2]) < 1e-6);
  console.log(
    process.version,
    sha.slice(0, 12),
    'main, rewrite, release native median µs',
    ...samples.map((xs) => {
      xs.sort((a, b) => a - b);
      return ((xs[5] + xs[6]) / 2).toFixed(2);
    }),
  );
});
