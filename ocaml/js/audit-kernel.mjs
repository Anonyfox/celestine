// Compare published output with a preserved rewrite build. This measures
// numerical changes. The independent physical comparison is audit-accuracy.mjs.
import assert from 'node:assert/strict';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { getAllPositions } from 'celestine/ephemeris';
import { findCrossings } from 'celestine/events';

if (!process.argv[2]) throw Error('Expected the previous dist directory');
const prior = name => import(pathToFileURL(resolve(process.argv[2], name + '.js')));
const old = await prior('ephemeris');
const events = await prior('events');
const angle = (a, b) => {
  const d = Math.abs(a - b);
  return 3600 * Math.min(d, 360 - d);
};
const maxima = new Map();
for (let i = 0; i <= 4096; i++) {
  const tt = 2378497 + (146097 * i) / 4096;
  for (const includeSpeed of [false, true]) {
    const options = { includeSpeed, includeNutation: Boolean(i % 2) };
    const previous = old.getAllPositions(tt, undefined, options);
    const current = getAllPositions(tt, undefined, options);
    assert.equal(current.size, previous.size);
    for (const [body, p] of current) {
      const q = previous.get(body);
      assert.equal(p.isRetrograde, q.isRetrograde);
      const shift = [
        angle(p.longitude, q.longitude),
        3600 * Math.abs(p.latitude - q.latitude),
        149597870.7 * Math.abs(p.distance - q.distance),
        3600 * Math.abs(p.longitudeSpeed - q.longitudeSpeed),
      ];
      assert.ok(shift.every(Number.isFinite));
      const last = maxima.get(body) ?? [0, 0, 0, 0];
      maxima.set(body, shift.map((v, k) => Math.max(v, last[k])));
    }
  }
}
console.log('4097 TT dates, speeds off/on. Max shifts in arcsec, arcsec, km, arcsec/day');
for (const [name, values] of maxima) console.log(name, ...values);
const args = ['Sun', Array.from({ length: 12 }, (_, i) => 30 * i), 2378497, 2524594];
const before = events.findCrossings(...args);
const after = findCrossings(...args);
assert.equal(before.length, 4800);
assert.deepEqual(before.map(e => e.target), after.map(e => e.target));
console.log('Solar ingresses, max shift in seconds',
  Math.max(...after.map((e, i) => 86400 * Math.abs(e.jd - before[i].jd))));
