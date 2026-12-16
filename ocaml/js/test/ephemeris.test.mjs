// Module 5 on the generated JS: the public surface and its agreement with main's build (dist/).
// Accuracy against JPL Horizons is the OCaml exam (ocaml/test/ephemeris); here: main and the
// rewrite agree within main's own precision plus the frame-of-date difference (≈ 0.3″/century,
// REWRITE.md behaviour changes), retrograde flags agree away from stations, and the API behaves.
import assert from 'node:assert/strict';
import { existsSync } from 'node:fs';
import { resolve } from 'node:path';
import { test } from 'node:test';
import * as e from '../dist/ephemeris.js';

const root = resolve(import.meta.dirname, '../../..');
const main = existsSync(resolve(root, 'node_modules/celestine-main/dist/ephemeris/index.js'))
  ? await import(resolve(root, 'node_modules/celestine-main/dist/ephemeris/index.js'))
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
const wrap = (x) => x - 360 * Math.round(x / 360);
const PLANETS = [
  'Sun',
  'Moon',
  'Mercury',
  'Venus',
  'Mars',
  'Jupiter',
  'Saturn',
  'Uranus',
  'Neptune',
  'Pluto',
];

test('agrees with main over 1800–2200 (main precision + frame difference)', needMain, () => {
  const r = rng(5);
  // main's budgets (″) plus the precession-rate difference at 2 centuries and margin
  const tol = {
    Sun: 1,
    Moon: 11,
    Mercury: 2,
    Venus: 2,
    Mars: 2.5,
    Jupiter: 3,
    Saturn: 3,
    Uranus: 5,
    Neptune: 6,
    Pluto: 5,
  };
  for (let k = 0; k < 400; k++) {
    const jd = 2378497 + r() * 146097;
    for (const b of PLANETS) {
      // main's Pluto is Meeus's theory, valid 1885–2099 only
      if (b === 'Pluto' && (jd < 2409543 || jd > 2487070)) continue;
      const m = main.ephemeris ? main.ephemeris.getPosition(b, jd) : main.getPosition(b, jd);
      const w = e.getPosition(b, jd);
      const dl = Math.abs(wrap(w.longitude - m.longitude)) * 3600;
      const db = Math.abs(w.latitude - m.latitude) * 3600;
      assert.ok(
        dl < tol[b] && db < tol[b],
        `${b} at ${jd}: Δλ ${dl.toFixed(3)}″ Δβ ${db.toFixed(3)}″`,
      );
      assert.ok(
        Math.abs(w.distance - m.distance) / m.distance < (b === 'Moon' ? 3e-4 : 1e-5),
        `${b} distance at ${jd}`,
      );
      if (Math.abs(m.longitudeSpeed) > 1e-3)
        assert.equal(w.isRetrograde, m.isRetrograde, `${b} retrograde at ${jd}`);
    }
  }
});

test('each per-body getter equals getPosition (its own entry point, same computation)', () => {
  const bodies = [
    'Sun',
    'Moon',
    'Mercury',
    'Venus',
    'Mars',
    'Jupiter',
    'Saturn',
    'Uranus',
    'Neptune',
    'Pluto',
    'Chiron',
    'Ceres',
    'Pallas',
    'Juno',
    'Vesta',
  ];
  const opts = [undefined, { includeSpeed: false }, { includeNutation: true }];
  for (let k = 0; k < 200; k++) {
    // 900–3100 CE: inside and outside every span (NaN fields must agree too)
    const jd = 2049807.5 + k * 4017.3;
    for (const b of bodies)
      for (const o of opts) assert.deepEqual(e[`get${b}Position`](jd, o), e.getPosition(b, jd, o));
  }
});

test('getAllPositions shares one date and matches per-body calls', () => {
  const jd = 2460000.5;
  const all = e.getAllPositions(jd);
  const obj = e.getAllPositions(jd, ['Mars', 'Sun']);
  assert.deepEqual(Object.keys(obj), ['Mars', 'Sun']);
  assert.deepEqual(Object.keys(all), [...e.DEFAULT_BODIES]);
  for (const b of e.DEFAULT_BODIES) assert.deepEqual(all[b], e.getPosition(b, jd));
  assert.deepEqual(obj.Mars, e.getMarsPosition(jd));
  assert.equal(e.isRetrograde('Mars', jd), e.getMarsPosition(jd).isRetrograde);
});

test('options, spans and errors', () => {
  const jd = 2451545.0;
  const p = e.getMarsPosition(jd, { includeSpeed: false });
  assert.equal(p.longitudeSpeed, 0);
  const n = e.getMarsPosition(jd, { includeNutation: true });
  assert.ok(Math.abs(wrap(n.longitude - e.getMarsPosition(jd).longitude)) < 0.01);
  assert.ok(Number.isNaN(e.getMarsPosition(2086000).longitude), 'before 1000 CE');
  assert.ok(Number.isNaN(e.getCeresPosition(2341973).longitude), 'small bodies before 1700');
  assert.ok(Number.isNaN(e.getCeresPosition(2524594 + 400).longitude), 'small bodies after 2200');
  assert.ok(Number.isFinite(e.getCeresPosition(jd).longitude));
  assert.throws(() => e.getPosition('Vulcan', jd), RangeError);
  assert.throws(() => e.getAllPositions(jd, ['Vulcan']), RangeError);
  assert.throws(() => e.getSunPosition(Number.NaN), TypeError);
  assert.equal(e.Planet.Mars, 'Mars');
});

test(
  "lunar points: shapes, mean points as main, true points within main's own error",
  needMain,
  () => {
    const r = rng(7);
    const w = (x) => x - 360 * Math.round(x / 360);
    for (let k = 0; k < 300; k++) {
      const jd = 2415020 + r() * 73050;
      const mn = e.getMeanNode(jd),
        tn = e.getTrueNode(jd),
        ml = e.getMeanLilith(jd),
        tl = e.getTrueLilith(jd);
      assert.ok(Math.abs(w(mn.southNode - mn.northNode - 180)) < 1e-9);
      assert.ok(mn.isRetrograde && mn.speed < 0);
      assert.ok(
        Math.abs(w(mn.northNode - main.getMeanNode(jd).northNode)) * 3600 < 5,
        `mean node ${jd}`,
      );
      assert.ok(
        Math.abs(w(ml.longitude - main.getMeanLilith(jd).longitude)) * 3600 < 10,
        `mean Lilith ${jd}`,
      );
      // main's true points are series approximations: up to 24′ (node) and 29° (Lilith) off ours,
      // which is within 37″ and 280″ of JPL Horizons' osculating elements (OCaml exam)
      assert.ok(
        Math.abs(w(tn.northNode - main.getTrueNode(jd).northNode)) < 0.5,
        `true node ${jd}`,
      );
      assert.ok(
        Math.abs(w(tl.longitude - main.getTrueLilith(jd).longitude)) < 35,
        `true Lilith ${jd}`,
      );
      assert.equal(e.getPosition('TrueNorthNode', jd).longitude, tn.northNode);
      assert.equal(e.getPosition('Lilith', jd).longitude, ml.longitude);
      assert.equal(e.getPosition('TrueLilith', jd).longitude, tl.longitude);
      assert.equal(e.getPosition('NorthNode', jd).latitude, 0);
    }
    assert.deepEqual([...e.DEFAULT_BODIES], [...main.DEFAULT_BODIES]);
  },
);

test('observation: places, phases, separations, disks and horizons behave (accuracy: OCaml exam vs Horizons)', () => {
  const r = rng(13);
  const ob = { latitude: 51.4769, longitude: 0, elevation: 46 };
  for (let k = 0; k < 200; k++) {
    const jd = 2415020 + r() * 73050;
    const p = e.observe('Moon', jd, ob);
    assert.ok(p.altitude >= -90 && p.altitude <= 90 && p.azimuth >= 0 && p.azimuth < 360);
    assert.ok(
      p.hourAngle >= -180 && p.hourAngle <= 180 && p.rightAscension >= 0 && p.rightAscension < 360,
    );
    assert.ok(p.distance > 0.0023 && p.distance < 0.0028);
    const ph = e.getPhase('Moon', jd, ob);
    assert.ok(ph.illumination >= 0 && ph.illumination <= 1);
    assert.ok(
      Math.abs(
        e.getAngularSeparation('Moon', 'Mars', jd) - e.getAngularSeparation('Mars', 'Moon', jd),
      ) < 1e-9,
    );
    assert.ok(
      Math.abs(e.getAngularSeparation('Moon', 'Sun', jd) - e.getPhase('Moon', jd).elongation) <
        1e-9,
    );
    const sd = e.getDiskRadius('Moon', jd);
    assert.ok(sd > 0.24 && sd < 0.285);
  }
  assert.ok(Math.abs(e.horizonAltitude('Sun', 'civil', 1) + 6) < 1e-12);
  assert.ok(
    Math.abs(
      e.horizonAltitude('Sun', 'standard', 1) + 34 / 60 + e.getDiskRadius('Sun', 2451545) * 0,
    ) < 0.3,
  );
  assert.ok(Number.isNaN(e.getDiskRadius('Ceres', 2451545)));
  assert.throws(() => e.observe('NorthNode', 2451545, ob), RangeError);
  assert.throws(() => e.getPhase('Sun', 2451545), RangeError);
  assert.throws(() => e.observe('Moon', 2451545, { latitude: 'x', longitude: 0 }), TypeError);
  assert.throws(() => e.horizonAltitude('Sun', 'dusk', 1), RangeError);
});

test(
  'orbits and arguments: agree with main where it overlaps, one consistent API',
  needMain,
  () => {
    const r = rng(17);
    const R = 180 / Math.PI;
    const w = (x) => x - 360 * Math.round(x / 360);
    const vsop = {
      Mercury: 'mercury',
      Venus: 'venus',
      Mars: 'mars',
      Jupiter: 'jupiter',
      Saturn: 'saturn',
      Uranus: 'uranus',
      Neptune: 'neptune',
    };
    for (let k = 0; k < 200; k++) {
      const jd = 2378497 + r() * 146097;
      const tau = (jd - 2451545) / 365250;
      for (const [b, n] of Object.entries(vsop)) {
        const h = e.getHeliocentricPosition(b, jd);
        // main: raw VSOP87D sums in radians (ecliptic of date), our longitudes in [0, 360). Tolerances:
        // main's truncated VSOP87D (its budgets reach 4.9″ for Neptune) plus the IAU 1976 vs derived
        // precession of its frame (≈ 0.3″/century); ours are examined against Horizons in OCaml
        assert.ok(
          Math.abs(w(h.longitude - main[`${n}HeliocentricLongitude`](tau) * R)) * 3600 < 5.5,
          `${b} longitude ${jd}`,
        );
        assert.ok(
          Math.abs(h.latitude - main[`${n}HeliocentricLatitude`](tau) * R) * 3600 < 3,
          `${b} latitude ${jd}`,
        );
        // main's truncated VSOP87D distances are off by up to 1.5e-5 (ours: 9e-7 vs Horizons)
        assert.ok(
          Math.abs(h.distance / main[`${n}HeliocentricDistance`](tau) - 1) < 3e-5,
          `${b} distance ${jd}`,
        );
      }
      const la = e.getLunarArguments(jd);
      const T = (jd - 2451545) / 36525;
      assert.ok(Math.abs(w(la.elongation - main.moonMeanElongation(T))) * 3600 < 60);
      assert.ok(Math.abs(w(la.ascendingNode - main.moonMeanAscendingNode(T))) * 3600 < 60);
      const _ka = e.keplerAnomalies(r() * 360, r() * 0.95);
    }
    for (const b of ['Mercury', 'Venus', 'Mars', 'Jupiter']) {
      const ours = e.getOrbitalElements(b, 2451545),
        m = main[`${b.toUpperCase()}_ORBITAL_ELEMENTS`];
      assert.ok(
        Math.abs(ours.semiMajorAxis / m.semiMajorAxis - 1) < 1e-3 &&
          Math.abs(ours.eccentricity - m.eccentricity) < 2e-3,
      );
      assert.ok(
        Math.abs(w(ours.longitudeOfPerihelion - m.perihelion)) < 0.5 &&
          Math.abs(ours.period / m.orbitalPeriod - 1) < 1e-3,
      );
    }
  },
);

test('orbits and arguments: identities and validation', () => {
  const r = rng(19);
  const D = Math.PI / 180;
  for (let k = 0; k < 500; k++) {
    const M = r() * 720 - 360,
      ecc = r() * 0.97;
    const { eccentricAnomaly: E, trueAnomaly: v, radiusRatio: q } = e.keplerAnomalies(M, ecc);
    assert.ok(Math.abs(E - (ecc * Math.sin(E * D)) / D - M) < 1e-9, `Kepler ${M} ${ecc}`);
    assert.ok(Math.abs(q - (1 - ecc * Math.cos(E * D))) < 1e-15);
    assert.ok(
      Math.abs(Math.cos(v * D) - (Math.cos(E * D) - ecc) / (1 - ecc * Math.cos(E * D))) < 1e-12,
    );
  }
  const el = e.getOrbitalElements('Earth', 2451545);
  assert.ok(Math.abs(el.period - 365.256) < 0.01 && el.synodicPeriod === Infinity);
  assert.ok(Math.abs(e.getHeliocentricPosition('Earth', 2451545).distance - 0.9833) < 1e-3);
  assert.throws(() => e.getHeliocentricPosition('Sun', 2451545), RangeError);
  assert.throws(() => e.getOrbitalElements('Moon', 2451545), RangeError);
  assert.throws(() => e.getHeliocentricPosition('Mars', 2451545, { frame: 'icrs' }), RangeError);
  assert.throws(() => e.keplerAnomalies(10, 1), RangeError);
  const rg = e.getSupportedRange('Mars');
  assert.ok(
    Number.isNaN(e.getMarsPosition(rg.start - 1).longitude) &&
      Number.isFinite(e.getMarsPosition(rg.start + 1).longitude),
  );
});
