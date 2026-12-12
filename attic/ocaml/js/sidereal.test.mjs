import { nativeSamples } from './native-samples.mjs';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import { greenwichMeanSiderealTime } from 'celestine/time';

test('native and generated GMST reproduce the ERFA meridian on 208 independent dates', t => {
  const fixture = new URL('../../src/houses/__fixtures__/erfa-angles.json', import.meta.url);
  const { rows } = JSON.parse(readFileSync(fixture, 'utf8'));
  const native = nativeSamples('gmst', rows.map(row => row.jd));
  assert.equal(rows.length, 208);
  assert.equal(native.length, rows.length);
  const rad = Math.PI / 180;
  let worst = 0;
  for (const [i, { jd, midheaven, longitude }] of rows.entries()) {
    // Invert the fixture generator's meridian projection using IAU 1980 obliquity.
    const t = (jd - 2451545) / 36525;
    const eps = (84381.448 + t * (-46.815 + t * (-0.00059 + t * 0.001813))) / 3600 * rad;
    const mc = midheaven * rad;
    const expected = Math.atan2(Math.sin(mc) * Math.cos(eps), Math.cos(mc)) / rad - longitude;
    for (const actual of [native[i], greenwichMeanSiderealTime(jd)]) {
      const wrapped = (actual - expected + 540) % 360 - 180;
      worst = Math.max(worst, Math.abs(wrapped) * 3600);
    }
  }
  t.diagnostic(`Maximum ERFA difference ${worst} arcsec`);
  assert.ok(worst < 5e-8, `maximum error ${worst} arcsec`);
});

test('both GMST kernels stay within the proved circular bound against exact integer arithmetic', t => {
  const grid = 2n ** 30n;
  const century = 36525n * grid;
  const denominator = 10000000n * century ** 3n;
  const turn = 86400n * denominator;
  let state = 0x5ed3;
  const random = () => (state = (Math.imul(state, 1664525) + 1013904223) >>> 0);
  const dates = [2305447, 2451545, 2634167, ...Array.from({ length: 2048 }, () =>
    2305447 + random() % (2634167 - 2305447) + (random() >>> 2) / Number(grid))];
  const native = nativeSamples('gmst', dates);
  let worst = 0;
  for (const [i, jd] of dates.entries()) {
    const ticks = BigInt(jd * Number(grid));
    const t = ticks - 2451545n * grid;
    // IAU 1982 seconds polynomial evaluated once over a common denominator.
    const seconds = ((ticks % grid) * 86400n * (denominator / grid))
      + 673105484100n * century ** 3n
      + 86401848128660n * t * century ** 2n
      + 931040n * t ** 2n * century - 62n * t ** 3n;
    const wrapped = ((seconds % turn) + turn) % turn;
    const expected = Number(wrapped * 360n) / Number(turn);
    for (const actual of [native[i], greenwichMeanSiderealTime(jd)]) {
      assert.ok(actual >= 0 && actual < 360);
      const diff = Math.abs(expected - actual);
      worst = Math.max(worst, Math.min(diff, 360 - diff));
      assert.ok(worst <= 1e-9, String(jd));
    }
  }
  t.diagnostic(`Maximum polynomial difference ${worst * 3600} arcsec`);
});
