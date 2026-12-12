import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';
import { calculateProgression } from 'celestine/progressions';
import { fromJulianDate } from 'celestine/time';
import { withMainBuild } from './main-build.mjs';

const rows = JSON.parse(readFileSync(new URL('../test/progressions/swiss.json', import.meta.url)));
const error = (a, b) => 3600 * Math.abs(((a - b + 540) % 360) - 180);
await withMainBuild(async (dir, sha) => {
  const main = await import(pathToFileURL(join(dir, 'dist/progressions/index.js')));
  console.log(sha.slice(0, 12), 'worst longitude / axis errors in arcseconds, main then rewrite');
  for (const method of [...new Set(rows.map(r => r.method))]) {
    const maxima = [0, 0, 0, 0];
    for (const row of rows.filter(r => r.method === method)) {
      for (const angleMethod of ['solar-arc', 'symbolic-time']) {
        const { birth, target, latitude, longitude } = row;
        const old = main.calculateProgression({ ...fromJulianDate(birth), timezone: 0, latitude, longitude },
          { ...fromJulianDate(target), timezone: 0 }, {
            type: method === 'SolarArc' ? 'solar-arc' : method.toLowerCase(),
            angleMethod: angleMethod === 'solar-arc' ? angleMethod : 'time-based',
          });
        const chart = calculateProgression(birth, target, row, { method, angleMethod });
        const reference = angleMethod === 'solar-arc' ? row.rotated : row.angles;
        assert.deepEqual(old.planets.map(p => p.name), chart.planets.slice(0, 7).map(p => p.position.body));
        for (const [j, planet] of chart.planets.slice(0, 7).entries()) {
          const prev = old.planets.find(p => p.name === planet.position.body);
          maxima[0] = Math.max(maxima[0], error(prev.longitude, row.positions[j]));
          maxima[2] = Math.max(maxima[2], error(planet.position.longitude, row.positions[j]));
        }
        for (const [j, axis] of ['ascendant', 'midheaven'].entries()) {
          maxima[1] = Math.max(maxima[1], error(old.angles[axis].longitude, reference[j]));
          maxima[3] = Math.max(maxima[3], error(chart.angles[axis], reference[j]));
        }
      }
    }
    console.log(method, ...maxima.map(x => x.toFixed(5)));
  }
});
