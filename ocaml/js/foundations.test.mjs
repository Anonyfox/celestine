import assert from 'node:assert/strict';
import test from 'node:test';
import { readFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { createRequire } from 'node:module';
import * as z from 'celestine/zodiac';
import * as time from 'celestine/time';
import * as h from 'celestine/houses';
import * as e from 'celestine/ephemeris';
import * as a from 'celestine/aspects';
const bits = new BigUint64Array(1),
  fl = new Float64Array(bits.buffer);
function next(x, up) {
  if (x === 0) return up ? Number.MIN_VALUE : -Number.MIN_VALUE;
  fl[0] = x;
  bits[0] += x > 0 === up ? 1n : -1n;
  return fl[0];
}
test('all neighboring zodiac cusps retain their sign through normalization', () => {
  for (let k = -48; k <= 48; k++)
    for (const [x, offset] of [
      [k * 30, 0],
      [next(k * 30, true), 0],
      [next(k * 30, false), -1],
    ]) {
      const p = z.eclipticToZodiac(x),
        expected = (((k + offset) % 12) + 12) % 12;
      assert.equal(p.sign, expected, String(x));
      assert.equal(z.sign(p.longitude), expected, String(x));
      assert.equal(p.degreeInSign, z.degreeInSign(x));
      assert.ok(p.degree >= 0 && p.degree < 30);
      assert.ok(p.longitude >= 0 && p.longitude < 360);
    }
});
test('decimal display agrees with binary64 toFixed on both sides of every rounding threshold', () => {
  for (let i = 0; i < 3000; i++) {
    const m = (i + 0.5) / 100;
    for (const x of [next(m, false), m, next(m, true)]) {
      const p = z.eclipticToZodiac(x);
      assert.equal(
        z.formatZodiacPosition(p, { decimalDegrees: true, includeSign: false }),
        x.toFixed(2) + '°',
        String(x),
      );
    }
  }
});
test('sign and dignity catalogue is immutable and includes overlapping rulership and exaltation', () => {
  assert.ok(Object.isFrozen(z.getSignInfo(z.Sign.Scorpio)));
  assert.equal(z.isExalted('Mercury', 5), true);
  assert.equal(z.getPlanetaryDignity('Mercury', 5).state, 'Domicile');
  assert.equal(z.EXALTATIONS.Mercury.degree, 15);
  assert.equal(
    z.getPlanetaryDignity('Mars', 9, 28).description,
    'Mars exalted in Capricorn at exact degree (28°)',
  );
  assert.equal(z.PLANET_SYMBOLS.Sun, '☉');
  assert.equal(z.DIGNITY_STRENGTH.FALL, -4);
  const cjs = createRequire(import.meta.url)('celestine/zodiac');
  assert.deepEqual(cjs.eclipticToZodiac(-0.25), z.eclipticToZodiac(-0.25));
});
test('resolved time supplies UT rotation and TT ephemeris for shared observers and houses', () => {
  const ut = time.asUT(2451545),
    site = { latitude: 69, longitude: 10 },
    i = time.resolveInstant(ut);
  assert.equal(i.tt, time.toTT(ut));
  let calls = 0;
  const custom = time.resolveInstant(ut, (t) => {
    calls++;
    assert.equal(t, ut);
    return 86400;
  });
  assert.equal(calls, 1);
  assert.equal(custom.tt, ut + 1);
  assert.equal(time.resolveInstant(ut, 0).tt, ut);
  assert.throws(() => time.resolveInstant(ut, Infinity));
  for (const system of h.houseSystems) {
    const houses = h.housesAtInstant(i, site, system);
    assert.deepEqual(houses, h.calculateHouses(ut, site, system));
    let sum = 0;
    for (let j = 1; j <= 12; j++) {
      const w = h.cuspWidth(houses, j);
      assert.ok(w > 0);
      sum += w;
    }
    assert.ok(Math.abs(sum - 360) < 1e-10);
    assert.throws(() => h.cuspWidth(houses, 13));
  }
  const c = h.housesAtInstant(custom, site, 'equal');
  assert.deepEqual(
    c,
    h.housesFromSidereal(
      time.greenwichMeanSiderealTime(ut) + 10,
      69,
      e.meanObliquity(custom.tt),
      'equal',
    ),
  );
  const observe = e.observerAtInstant(i, site);
  for (const body of ['Sun', 'Moon', 'Venus'])
    assert.deepEqual(observe(body), e.observeBody(body, i.tt, site));
  assert.throws(() => observe('NorthNode'));
  const customSun = e.observerAtInstant(custom, site)('Sun');
  assert.ok(Math.abs(customSun.azimuth - e.observeBody('Sun', custom.tt, site).azimuth) > 0.1);
});
test('aspect groups preserve identity and order, including arbitrary user names', () => {
  const edges = a.findAllAspects([
    { name: '__proto__', longitude: 15 },
    { name: 'A', longitude: 105 },
    { name: 'B', longitude: 195 },
  ]);
  const { byBody, byType } = a.indexAspects(edges);
  for (const [name, xs] of byBody)
    assert.deepEqual(
      xs,
      edges.filter((x) => x.body1 === name || x.body2 === name),
    );
  for (const [kind, xs] of byType) {
    assert.deepEqual(
      xs,
      edges.filter((x) => x.type === kind),
    );
    assert.ok(xs.every((x) => edges.includes(x)));
  }
  assert.equal(
    a.indexAspects([{ ...edges[0], body1: 'same', body2: 'same' }]).byBody.get('same').length,
    1,
  );
  assert.equal(a.midpoint(350, 10), 0);
  assert.equal(a.signedAngle(180, 0), 180);
  assert.equal(a.angularSeparation(0, Number.MIN_VALUE), Number.MIN_VALUE);
  assert.equal(a.aspectDefinitions.find((x) => x.type === 'square').symbol, '□');
});
test('compiled matching snapshots configuration and reports all eligible orbs in stable order', () => {
  const cfg = { aspectTypes: ['square', 'trine'], orbs: { square: 15, trine: 15 } },
    m = a.aspectMatcher(cfg);
  cfg.orbs.square = 0;
  assert.deepEqual(
    m.matching(105).map((x) => x.type),
    ['square', 'trine'],
  );
  assert.deepEqual(
    a.findMatchingAspects(105, cfg).map((x) => x.type),
    ['trine'],
  );
  assert.equal(
    m.between([{ name: 'A', longitude: 0 }], [{ name: 'B', longitude: 105 }])[0].type,
    'square',
  );
  assert.throws(() => m.matching(NaN));
});

test('published Zodiac bundles execute without planetary coefficient tables', async () => {
  const { build } = await import('esbuild'),
    { gzipSync } = await import('fflate'),
    { fileURLToPath } = await import('node:url');
  for (const [name, min, gzip] of [
    ['*', 8279, 3351],
    ['eclipticToZodiac', 3691, 1681],
    ['getPlanetaryDignity', 5078, 2146],
  ]) {
    const out = await build({
      stdin: {
        contents: `export ${name === '*' ? '*' : '{' + name + '}'} from 'celestine/zodiac'`,
        resolveDir: fileURLToPath(new URL('.', import.meta.url)),
      },
      format: 'esm',
      platform: 'neutral',
      minify: true,
      bundle: true,
      write: false,
      logLevel: 'silent',
    });
    const o = out.outputFiles[0];
    assert.ok(
      o.contents.length <= min && gzipSync(o.contents, { level: 9, mtime: 0 }).length <= gzip,
    );
    assert.ok(!o.text.includes('440250710'));
    const bundled = await import(
      'data:text/javascript;base64,' + Buffer.from(o.contents).toString('base64')
    );
    if (bundled.eclipticToZodiac)
      assert.equal(bundled.eclipticToZodiac(0).formatted, '0°00\'00" Aries');
    if (bundled.getPlanetaryDignity)
      assert.equal(bundled.getPlanetaryDignity('Sun', 4).strength, 5);
  }
});

test('all 120 dignity classifications and twelve sign records agree with the reference', async () => {
  const ref = await import('../../src/zodiac/index.ts');
  const { ASPECT_SYMBOLS } = await import('../../src/aspects/constants.ts');
  for (const d of a.aspectDefinitions) assert.equal(d.symbol, ASPECT_SYMBOLS[d.type]);
  assert.deepEqual(z.SIGN_DATA, ref.SIGN_DATA);
  for (let s = 0; s < 12; s++) {
    assert.deepEqual(z.getSignInfo(s), ref.getSignInfo(s));
    for (const p of Object.values(ref.Planet))
      for (const d of [undefined, ref.EXALTATIONS[p]?.degree]) {
        assert.deepEqual(z.getPlanetaryDignity(p, s, d), ref.getPlanetaryDignity(p, s, d));
      }
  }
  assert.deepEqual(
    Object.keys(z)
      .filter((k) => k in ref)
      .sort(),
    Object.keys(ref).sort(),
  );
});

test('equatorial Cartesian components agree with MPFR at poles and high obliquity', () => {
  const cases = JSON.parse(readFileSync(new URL('../test/harmonic_accuracy/frames.json', import.meta.url)));
  const reader = fileURLToPath(new URL('../../_build/default/ocaml/test/ephemeris_reader.exe', import.meta.url));
  const input = cases.map(row => 'equatorial ' + row.slice(0, 4).join(' ')).join('\n') + '\n';
  const native = execFileSync(reader, { input, encoding: 'utf8' }).trim().split('\n');
  cases.forEach(([longitude, latitude, obliquity, distance, x, y, z], i) => {
    const js = e.equatorialVector(obliquity, { longitude, latitude, distance, longitudeSpeed: 0, isRetrograde: false });
    for (const [a, b, c] of [[js.x, js.y, js.z], native[i].split(' ').map(Number)]) {
      assert.ok(Math.abs(a-x) <= 8e-13 && Math.abs(b-y) <= 2.4e-12 && Math.abs(c-z) <= 2.4e-12);
    }
  });
});
