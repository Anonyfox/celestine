import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';
import assert from 'node:assert/strict';
import { findAspectTimes } from 'celestine/events';
import { withMainBuild } from './main-build.mjs';

const rows = JSON.parse(
  readFileSync(new URL('../../src/events/__fixtures__/horizons-events.json', import.meta.url)),
);
await withMainBuild(async (dir, sha) => {
  const main = await import(pathToFileURL(join(dir, 'dist/events/index.js')));
  const stats = new Map();
  for (const r of rows.filter((r) => r.kind === 'phase' || r.kind === 'aspect')) {
    for (const [jd, nutation] of r.fixed !== undefined
      ? [
          [r.jd, true],
          [r.jdMean, false],
        ]
      : [[r.jd, false]]) {
      const target = r.targetBody ?? r.fixed,
        angle = Math.min(r.angle, 360 - r.angle),
        a = jd - 0.05,
        b = jd + 0.05;
      const existing =
        r.kind === 'phase'
          ? main.findLunarPhases(a, b, { phases: [r.phase] })
          : main.findAspectTimes(r.body, target, a, b, {
              angles: [angle],
              includeNutation: nutation,
            });
      const rewrite = findAspectTimes(
        { moving: r.body, target: r.targetBody ?? { longitude: r.fixed }, aspect: angle },
        { start: a, end: b, includeNutation: nutation },
      );
      assert.equal(existing.length, 1);
      assert.equal(rewrite.length, 1);
      const key = r.kind === 'phase' ? 'phase' : r.targetBody ? 'moving' : 'fixed';
      const stat = stats.get(key) ?? { n: 0, main: 0, rewrite: 0 };
      stat.n++;
      stat.main = Math.max(stat.main, Math.abs(existing[0].jd - jd) * 86400);
      stat.rewrite = Math.max(stat.rewrite, Math.abs(rewrite[0].jd - jd) * 86400);
      stats.set(key, stat);
    }
  }
  console.log(sha.slice(0, 12), 'worst absolute TT seconds', Object.fromEntries(stats));
});
