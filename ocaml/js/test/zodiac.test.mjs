// Module 8 exam on the generated JS: the public surface against main's build (dist/) on a large
// seeded sweep, plus main's own test cases. Main's normalisation ((l % 360) + 360) % 360 rounds
// in the addition, so its longitude is off by up to ~6e-14° even for inputs already in [0, 360);
// where that rounding changes a label, the rewrite's exact value is shown to be the right one.
import assert from 'node:assert/strict';
import { existsSync } from 'node:fs';
import { resolve } from 'node:path';
import { test } from 'node:test';
import * as z from '../dist/zodiac.js';

const root = resolve(import.meta.dirname, '../../..');
const main = existsSync(resolve(root, 'node_modules/celestine-main/dist/zodiac/index.js'))
  ? await import(resolve(root, 'node_modules/celestine-main/dist/zodiac/index.js'))
  : null;
const needMain = { skip: main ? false : 'main build missing (npm ci installs celestine-main)' };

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

/** Main's split, but on the exactly normalised longitude. */
function exactSplit(l) {
  const sign = Math.floor(l / 30);
  const x = l % 30;
  const degree = Math.floor(x);
  const mf = (x - degree) * 60;
  const minute = Math.floor(mf);
  const second = Math.min(Math.round((mf - minute) * 60), 59);
  return { sign, degree, minute, second };
}

test(
  'eclipticToZodiac equals main on 300,000 seeded longitudes (exact where main rounds)',
  needMain,
  () => {
    const r = rng(0x5eed);
    let n = 0;
    let mainRounded = 0;
    let mainWrongSign = 0;
    const byKind = [0, 0, 0, 0, 0];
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
      const b = main.eclipticToZodiac(l);
      assert.deepEqual(Object.keys(a), Object.keys(b));
      assert.ok(
        Math.abs(a.longitude - b.longitude) < 1e-9 * Math.max(1, Math.abs(l)) ||
          Math.abs(Math.abs(a.longitude - b.longitude) - 360) < 1e-9,
      );
      const same =
        a.sign === b.sign &&
        a.degree === b.degree &&
        a.minute === b.minute &&
        a.second === b.second;
      if (same) {
        assert.equal(a.formatted, b.formatted);
        assert.equal(a.signName, b.signName);
        if (a.longitude === b.longitude) assert.equal(a.degreeInSign, b.degreeInSign);
      } else {
        // only main's rounded normalisation can split the labels
        assert.notEqual(a.longitude, b.longitude, `l=${l}`);
        mainRounded++;
        byKind[k]++;
        if (a.sign !== b.sign) mainWrongSign++;
      }
      // the rewrite's label is main's rule applied to the exact normalised longitude
      const e = exactSplit(a.longitude);
      assert.ok(
        a.sign === e.sign &&
          a.degree === e.degree &&
          a.minute === e.minute &&
          a.second === e.second,
        `l=${l}`,
      );
      n++;
    }
    assert.equal(n, 300_000);
    // reported, not tuned: labels where main's rounded normalisation differs from the exact one
    console.log(
      `# zodiac sweep: ${mainRounded} labels differ by main's rounding (${mainWrongSign} in the sign); by kind ${byKind}`,
    );
  },
);

test(
  'main places 29.99999999999999° (and similar) in the wrong sign; the rewrite does not',
  needMain,
  () => {
    const l = 29.999999999999993;
    assert.equal(main.eclipticToZodiac(l).sign, 1); // main: Taurus (l + 360 rounds to 390)
    assert.equal(z.eclipticToZodiac(l).sign, 0);
    assert.equal(z.eclipticToZodiac(l).longitude, l);
  },
);

test('formatZodiacPosition equals main for every option combination', needMain, () => {
  const r = rng(7);
  for (let i = 0; i < 20_000; i++) {
    const l = i < 3000 ? i / 100 + (i % 7) * 30 : r() * 360;
    const p = z.eclipticToZodiac(l);
    for (let m = 0; m < 16; m++) {
      const o = {
        includeSeconds: !!(m & 1),
        includeSign: !!(m & 2),
        useSymbol: !!(m & 4),
        decimalDegrees: !!(m & 8),
      };
      assert.equal(z.formatZodiacPosition(p, o), main.formatZodiacPosition(p, o), `${l} ${m}`);
    }
    assert.equal(z.formatZodiacPosition(p), main.formatZodiacPosition(p));
    assert.equal(z.formatZodiacPosition(p, {}), main.formatZodiacPosition(p, {}));
  }
});

test('dignities, sign data, enums and tables equal main', needMain, () => {
  for (const planet of Object.values(main.Planet))
    for (let s = 0; s < 12; s++) {
      for (const d of [undefined, 0, 3.5, 15, 15.9, 19, 21.2, 27, 28, 29.99])
        assert.deepStrictEqual(
          z.getPlanetaryDignity(planet, s, d),
          main.getPlanetaryDignity(planet, s, d),
        );
      assert.equal(z.isRuler(planet, s), main.isRuler(planet, s));
      assert.equal(z.isExalted(planet, s), main.isExalted(planet, s));
      assert.equal(z.isDetriment(planet, s), main.isDetriment(planet, s));
      assert.equal(z.isFall(planet, s), main.isFall(planet, s));
    }
  for (const k of [
    'SIGN_DATA',
    'PLANETARY_RULERSHIPS',
    'EXALTATIONS',
    'PLANET_SYMBOLS',
    'DIGNITY_STRENGTH',
    'Sign',
    'Element',
    'Modality',
    'Polarity',
    'Planet',
    'DignityState',
  ]) {
    assert.deepStrictEqual(z[k], main[k], k);
    assert.deepEqual(Object.keys(z[k]), Object.keys(main[k]), k);
  }
  for (let s = 0; s < 12; s++) {
    assert.deepEqual(Object.keys(z.getSignInfo(s)), Object.keys(main.getSignInfo(s)));
    assert.equal(z.getSignInfo(s), z.SIGN_DATA[s]);
    assert.equal(z.getSignName(s), main.getSignName(s));
    assert.equal(z.getSignSymbol(s), main.getSignSymbol(s));
  }
  // the library's errors: RangeError out of the domain, TypeError for a wrong kind (main: Error)
  assert.throws(() => z.getSignInfo(12), RangeError);
  assert.throws(() => z.getSignInfo(-1), RangeError);
  assert.throws(() => z.getSignInfo(1.5), RangeError);
});

test("main's cases: boundaries, normalisation, DMS, Meeus 25.a, format, errors", () => {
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
