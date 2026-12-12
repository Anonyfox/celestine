// Sweep against a supplied previous JS build, independently of the Horizons checks.
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import assert from 'node:assert/strict';
import * as now from 'celestine/ephemeris';
if (!process.argv[2]) throw Error('Expected previous ephemeris.js');
const before = await import(pathToFileURL(resolve(process.argv[2])).href);
const dates = Array.from({ length: 4097 }, (_, i) => 2451545 + 365250 * (i / 4096 - 0.5));
for (let i = 0; i <= 4; i++) {
  const t = 2451545 + 365250 * 0.201 * ((2 * i) / 4 - 1);
  dates.push(t - 1e-5, t, t + 1e-5);
}
for (const body of ['Venus', 'Mars', 'Saturn', 'Moon']) {
  const max = [0, 0, 0, 0];
  for (const [i, t] of dates.entries()) {
    const options = { includeNutation: !!(i % 2) };
    const a = before.getPosition(body, t, options),
      b = now.getPosition(body, t, options);
    const p = now.getPosition(body, t, { ...options, includeSpeed: false });
    assert.equal(p.longitude, b.longitude);
    assert.equal(p.latitude, b.latitude);
    assert.equal(p.distance, b.distance);
    assert.equal(p.longitudeSpeed, 0);
    const e = [
      Math.abs(((a.longitude - b.longitude + 540) % 360) - 180) * 3600,
      Math.abs(a.latitude - b.latitude) * 3600,
      Math.abs(a.distance - b.distance) * 149597870.7,
      Math.abs(a.longitudeSpeed - b.longitudeSpeed) * 3600,
    ];
    e.forEach((v, j) => {
      assert.ok(Number.isFinite(v));
      max[j] = Math.max(v, max[j]);
    });
  }
  const limits = body === 'Moon' ? [0, 0, 0, 0] : [1.1e-7, 1.1e-7, 3.6e-5, 4.2e-7];
  max.forEach((v, k) => assert.ok(v <= limits[k], body + ' exceeds its before/after envelope'));
  console.log(body, dates.length, 'max change (arcsec, arcsec, km, arcsec/day)', ...max);
}
