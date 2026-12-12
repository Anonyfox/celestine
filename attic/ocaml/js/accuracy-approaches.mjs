import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { angularSeparation } from 'celestine/ephemeris';
import { findClosestApproaches, findLunarOccultations } from 'celestine/events';

const cases = JSON.parse(readFileSync(new URL('../test/approaches/de440.json', import.meta.url)));
console.log('case query count max-TT-s max-UT1-s max-angle-at-reference-TT-arcsec');
for (const c of cases) {
  const site = c.site ? { latitude: c.site[0], longitude: c.site[1] } : undefined;
  for (const op of ['approaches', 'occultations']) {
    if (op === 'occultations' && (!site || c.bodies[0] !== 'Moon')) continue;
    const contacts = op === 'occultations';
    const result = contacts
      ? findLunarOccultations(c.bodies[1], site, c.start, c.end)
      : findClosestApproaches(...c.bodies, c.start, c.end, site);
    const expected = c.events.filter(([kind, , , , , overlap]) =>
      contacts ? kind !== 'closest' || overlap : kind === 'closest',
    );
    assert.deepEqual(
      result.map((e) => e.kind ?? 'closest'),
      expected.map((e) => e[0]),
    );
    let tt = 0,
      ut = 0,
      angle = 0;
    for (const [i, [, t, d, , u]] of expected.entries()) {
      tt = Math.max(tt, Math.abs(result[i].jd - t) * 86400);
      ut = Math.max(ut, Math.abs(result[i].jdUT - u) * 86400);
      angle = Math.max(angle, Math.abs(angularSeparation(...c.bodies, t, site) - d) * 3600);
    }
    console.log(c.name, op, result.length, ...[tt, ut, angle].map((x) => x.toFixed(5)));
  }
}
