// Module 8 exam on the generated JS: the public surface on a large seeded sweep, plus 0.9.0's own
// test cases. 0.9.0's normalisation ((l % 360) + 360) % 360 rounded in the addition, so its
// longitude was off by up to ~6e-14° even for inputs already in [0, 360); the labels here come
// from the exactly normalised longitude.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import * as z from '../dist/zodiac.js';

function rng(seed) {
  let s = seed >>> 0;
  return () => {
    s = (s + 0x6d2b79f5) >>> 0;
    let t = s;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

/** 0.9.0's split, but on the exactly normalised longitude. */
function exactSplit(l) {
  const sign = Math.floor(l / 30);
  const x = l % 30;
  const degree = Math.floor(x);
  const mf = (x - degree) * 60;
  const minute = Math.floor(mf);
  const second = Math.min(Math.round((mf - minute) * 60), 59);
  return { sign, degree, minute, second };
}

test('eclipticToZodiac labels the exactly normalised longitude on 300,000 seeded longitudes', () => {
  const r = rng(0x5eed);
  let n = 0;
  for (let i = 0; i < 300_000; i++) {
    const k = i % 5;
    const l =
      k === 0
        ? r() * 360
        : k === 1
          ? r() * 3600 - 1800
          : k === 2
            ? Math.round(r() * 24 - 12) * 30 + (r() - 0.5) * 1e-12
            : k === 3
              ? Math.floor(r() * 1296000) / 3600
              : (r() - 0.5) * 10 ** Math.floor(r() * 16);
    const a = z.eclipticToZodiac(l);
    // the label is 0.9.0's rule applied to the exact normalised longitude
    const e = exactSplit(a.longitude);
    assert.ok(
      a.sign === e.sign && a.degree === e.degree && a.minute === e.minute && a.second === e.second,
      `l=${l}`,
    );
    n++;
  }
  assert.equal(n, 300_000);
});

test('29.99999999999999° (and similar) stays in its sign (0.9.0 put it in Taurus)', () => {
  const l = 29.999999999999993;
  assert.equal(z.eclipticToZodiac(l).sign, 0);
  assert.equal(z.eclipticToZodiac(l).longitude, l);
});

test('getSignInfo: SIGN_DATA entries, errors', () => {
  for (let s = 0; s < 12; s++) assert.equal(z.getSignInfo(s), z.SIGN_DATA[s]);
  // the library's errors: RangeError out of the domain, TypeError for a wrong kind (0.9.0: Error)
  assert.throws(() => z.getSignInfo(12), RangeError);
  assert.throws(() => z.getSignInfo(-1), RangeError);
  assert.throws(() => z.getSignInfo(1.5), RangeError);
});

test("0.9.0's cases: boundaries, normalisation, DMS, Meeus 25.a, format, errors", () => {
  const signs = [0, 30, 60, 90, 120, 150, 180, 210, 240, 270, 300, 330];
  for (const [i, l] of signs.entries()) assert.equal(z.eclipticToZodiac(l).sign, i);
  const is = (l, sign, degree, minute, second) => {
    const p = z.eclipticToZodiac(l);
    assert.deepEqual(
      [p.sign, p.degree, p.minute, p.second],
      [sign, degree, minute, second],
      `${l}`,
    );
  };
  is(360, 0, 0, 0, 0);
  is(361, 0, 1, 0, 0);
  is(390, 1, 0, 0, 0);
  is(-1, 11, 29, 0, 0);
  is(-30, 11, 0, 0, 0);
  is(-45, 10, 15, 0, 0);
  is(1080, 0, 0, 0, 0);
  is(-720, 0, 0, 0, 0);
  is(15.5, 0, 15, 30, 0);
  is(15.508333, 0, 15, 30, 30);
  is(15.254167, 0, 15, 15, 15);
  is(15.516389, 0, 15, 30, 59);
  is(217.411111, 7, 7, 24, 40);
  assert.equal(z.eclipticToZodiac(29.999999).sign, 0);
  assert.equal(z.eclipticToZodiac(359.999999).sign, 11);
  assert.equal(z.eclipticToZodiac(30.000001).sign, 1);
  assert.equal(z.eclipticToZodiac(15.5).formatted, '15°30\'00" Aries');
  assert.equal(z.eclipticToZodiac(217.411111).formatted, '7°24\'40" Scorpio');
  assert.deepEqual(
    [0, 180, 360, 361, -1].map((l) => z.eclipticToZodiac(l).longitude),
    [0, 180, 0, 1, 359],
  );
  for (const bad of [Number.NaN, Infinity, -Infinity])
    assert.throws(() => z.eclipticToZodiac(bad), TypeError);
  const p = z.eclipticToZodiac(15.5125);
  assert.equal(z.formatZodiacPosition(p), '15°30\'45" Aries');
  assert.equal(z.formatZodiacPosition(p, { includeSeconds: false }), "15°30' Aries");
  assert.equal(z.formatZodiacPosition(p, { decimalDegrees: true }), '15.51° Aries');
  assert.equal(z.formatZodiacPosition(p, { useSymbol: true }), '15°30\'45" ♈');
  assert.equal(z.formatZodiacPosition(p, { includeSign: false }), '15°30\'45"');
  const venus = z.getPlanetaryDignity(z.Planet.Mars, z.Sign.Capricorn, 28);
  assert.equal(venus.state, z.DignityState.Exaltation);
  assert.equal(venus.exaltationDegree, 28);
  assert.equal('exaltationDegree' in z.getPlanetaryDignity('Mars', 0), false);
});
