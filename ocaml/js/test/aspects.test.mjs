// Module 10 exam on the generated JS: the public surface on large seeded sweeps, plus 0.9.0's own
// cases. Documented differences from 0.9.0 (ocaml/docs/aspects.md):
// 1. applying/separating is the sign of the instantaneous rate (Spec.Aspects.applying_iff); 0.9.0
//    compared now with one day later, which is wrong whenever the aspect perfects (or the pair
//    crosses 0°/180°) within that day. Every applying flag is checked against a 1e-6-day step.
// 2. Longitudes are normalised exactly; 0.9.0's ((x % 360) + 360) % 360 rounded, and its
//    normalizeAngle snapped [360 − 1e-4, 360) to 0, which put those longitudes in Aries.
// 3. Pattern bodies keep their construction order; 0.9.0's duplicate checks sorted the bodies of
//    already-returned T-squares, yods and mystic rectangles in place.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import * as a from '../dist/aspects.js';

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

const ALL = [
  'conjunction',
  'sextile',
  'square',
  'trine',
  'opposition',
  'semi-sextile',
  'semi-square',
  'quintile',
  'sesquiquadrate',
  'biquintile',
  'quincunx',
  'septile',
  'novile',
  'decile',
];

const lon = (r) => {
  const k = r();
  return k < 0.6
    ? r() * 360
    : k < 0.8
      ? r() * 2000 - 1000
      : k < 0.9
        ? Math.round(r() * 24) * 15 + (r() - 0.5) * 1e-3
        : Math.round(r() * 12) * 30 + (r() - 0.5) * 1e-9;
};

test('normalizeAngle and getSignIndex are exact just below 360°', () => {
  // 0.9.0 snapped 359.99995° to 0 and put it in Aries
  assert.equal(a.getSignIndex(359.99995), 11);
  assert.equal(a.normalizeAngle(359.99995), 359.99995);
});

/** The deviation from `angle` after `h` days, from the exact signed difference. */
function devAfter(b1, b2, angle, h) {
  let y = (b2.longitude - b1.longitude) % 360;
  y += (b2.longitudeSpeed - b1.longitudeSpeed) * h;
  y = (((y % 360) + 540) % 360) - 180;
  return Math.abs(Math.abs(y) - angle);
}

function randomChart(r, withSpeeds = true) {
  const n = 2 + Math.floor(r() * 14);
  return Array.from({ length: n }, (_, i) => {
    const b = { name: `B${i}`, longitude: lon(r) };
    if (withSpeeds && r() < 0.85) b.longitudeSpeed = i === 1 ? 11 + r() * 4 : r() * 4 - 1.5;
    return b;
  });
}

function randomConfig(r) {
  const k = Math.floor(r() * 7);
  if (k === 0) return undefined;
  if (k === 1) return { aspectTypes: ALL };
  if (k === 2)
    return { aspectTypes: ['trine', 'square', 'quincunx'], orbs: { trine: 10, quincunx: 4 } };
  if (k === 3) return { outOfSignPenalty: 0.3, minimumStrength: 25 };
  if (k === 4)
    return { includeOutOfSign: false, includeApplying: false, orbs: { conjunction: 12 } };
  if (k === 5) return { aspectTypes: ALL, orbs: { septile: 2, decile: 1.5, opposition: 10 } };
  return {};
}

const KEYS = [
  'body1',
  'body2',
  'type',
  'angle',
  'separation',
  'deviation',
  'orb',
  'strength',
  'isApplying',
  'isOutOfSign',
  'symbol',
];

test('findAllAspects: shapes and applying flags on 30,000 seeded charts', () => {
  const r = rng(20261212);
  let aspects = 0;
  let unresolved = 0;
  for (let c = 0; c < 30_000; c++) {
    const bodies = randomChart(r);
    const config = randomConfig(r);
    const ours = a.findAllAspects(bodies, config);
    for (const p of ours) {
      assert.deepEqual(Object.keys(p), KEYS);
      if (p.isApplying !== null) {
        const b1 = bodies.find((b) => b.name === p.body1);
        const b2 = bodies.find((b) => b.name === p.body2);
        // a step well inside the linear piece (Spec.Aspects.dev_local): below 1e-6 day and a
        // quarter of the distance to the nearest kink (exact aspect, 0° or 180°)
        let y = (b2.longitude - b1.longitude) % 360;
        y = (((y % 360) + 540) % 360) - 180;
        const w = Math.abs(b2.longitudeSpeed - b1.longitudeSpeed);
        const kink = Math.min(Math.abs(Math.abs(y) - p.angle), Math.abs(y), 180 - Math.abs(y));
        const h = Math.min(1e-6, (0.25 * kink) / w);
        if (kink < 1e-10) {
          // perfected to within binary64 rounding of the longitudes: no step can resolve it
          unresolved++;
        } else {
          const truth = devAfter(b1, b2, p.angle, h) < devAfter(b1, b2, p.angle, 0);
          assert.equal(p.isApplying, truth, `chart ${c} ${p.body1}-${p.body2} applying`);
        }
      }
      aspects++;
    }
  }
  assert.ok(aspects > 100_000, `${aspects}`);
  console.log(
    `# aspects sweep: ${aspects} aspects, applying flags confirmed by a small step except ${unresolved} within 1e-10° of exact`,
  );
});

function syntheticAspects(r) {
  const types = ['conjunction', 'sextile', 'square', 'trine', 'opposition', 'quincunx'];
  const pool = 3 + Math.floor(r() * 10);
  const count = Math.floor(r() * pool * pool * 1.5);
  const out = [];
  for (let i = 0; i < count; i++) {
    const x = Math.floor(r() * pool);
    const y = r() < 0.03 ? x : Math.floor(r() * pool);
    const type = r() < 0.9 ? types[Math.floor(r() * types.length)] : 'semi-square';
    out.push({
      body1: `B${x}`,
      body2: `B${y}`,
      type,
      angle: 0,
      separation: 0,
      deviation: r(),
      orb: 8,
      strength: Math.round(r() * 100),
      isApplying: r() < 0.5,
      isOutOfSign: false,
    });
  }
  return out;
}

const DETECTORS = [
  'findPatterns',
  'detectGrandCross',
  'detectKite',
  'detectMysticRectangle',
  'detectGrandTrine',
  'detectTSquare',
  'detectYod',
  'detectStellium',
];

test('pattern detectors on 2,000 synthetic aspect lists and 2,000 charts: no mutation, coverage', () => {
  const r = rng(377);
  const seen = new Map();
  for (let i = 0; i < 4_000; i++) {
    const aspects =
      i % 2
        ? syntheticAspects(r)
        : a.findAllAspects(randomChart(r, false), {
            aspectTypes: ['conjunction', 'sextile', 'square', 'trine', 'opposition', 'quincunx'],
            orbs: {
              conjunction: 12,
              sextile: 8,
              square: 10,
              trine: 10,
              opposition: 12,
              quincunx: 5,
            },
          });
    const before = JSON.stringify(aspects);
    for (const d of DETECTORS) {
      const ps = a[d](aspects);
      if (d === 'findPatterns') for (const p of ps) seen.set(p.type, (seen.get(p.type) ?? 0) + 1);
    }
    // no detector mutates its input (checked once after all of them)
    assert.equal(JSON.stringify(aspects), before, `a detector mutated list ${i}`);
  }
  for (const t of Object.values(a.PatternType))
    assert.ok((seen.get(t) ?? 0) > 15, `too few ${t}: ${seen.get(t)}`);
});

test('pattern bodies are exactly the input name strings, in construction order', () => {
  const aspects = a.findAllAspects(
    [
      { name: 'Sun', longitude: 10 },
      { name: 'Moon', longitude: 190 },
      { name: 'Mars', longitude: 100 },
      { name: 'Venus', longitude: 280 },
    ],
    { aspectTypes: ['square', 'opposition'] },
  );
  const ts = a.detectTSquare(aspects);
  assert.equal(ts.length, 4);
  for (const p of ts)
    assert.equal(
      p.description,
      `T-Square with ${p.bodies[2]} as apex, ${p.bodies[0]}-${p.bodies[1]} opposition`,
    );
  const gc = a.detectGrandCross(aspects);
  assert.equal(gc.length, 1);
  assert.deepEqual([...gc[0].bodies].sort(), ['Mars', 'Moon', 'Sun', 'Venus']);
});

test("0.9.0's cases (JPL J2000 positions, filters, orbs)", () => {
  const J2000 = {
    Sun: [280.3689092],
    Moon: [223.323786, 12.021183],
    Mercury: [271.8892699, 1.556254],
    Venus: [241.5657794, 1.24],
    Mars: [327.9632921, 0.52],
    Jupiter: [25.2530685, 0.083],
    Saturn: [40.3956366, 0.033],
    Uranus: [314.809168, 0.012],
    Neptune: [303.1930003, 0.006],
    Pluto: [251.4547644, 0.004],
  };
  const bodies = (names) =>
    names.map((name) => ({ name, longitude: J2000[name][0], longitudeSpeed: J2000[name][1] }));
  assert.equal(a.findAllAspects(bodies(['Sun', 'Mercury'])).length, 0);
  const wide = a.findAllAspects(bodies(['Sun', 'Mercury']), { orbs: { conjunction: 10 } });
  assert.equal(wide.length, 1);
  assert.equal(wide[0].type, 'conjunction');
  assert.ok(Math.abs(wide[0].deviation - 8.48) < 0.01);
  const sm = a.findAllAspects(bodies(['Sun', 'Moon']));
  assert.equal(sm.length, 1);
  assert.equal(sm[0].type, 'sextile');
  const all = a.calculateAspects(bodies(Object.keys(J2000)));
  assert.equal(all.pairsChecked, 45);
  for (const x of all.aspects)
    assert.ok(x.strength >= 0 && x.strength <= 100 && x.deviation <= x.orb);
  for (let i = 1; i < all.aspects.length; i++)
    assert.ok(all.aspects[i - 1].strength >= all.aspects[i].strength);
  const sun = { name: 'Sun', longitude: 0, longitudeSpeed: 1 };
  assert.equal(
    a.detectAspect(sun, { name: 'Mars', longitude: 93, longitudeSpeed: 0.5 }).isApplying,
    true,
  );
  assert.equal(
    a.detectAspect(sun, { name: 'Mars', longitude: 87, longitudeSpeed: 0.5 }).isApplying,
    false,
  );
  assert.equal(
    a.detectAspect({ name: 'Sun', longitude: 0 }, { name: 'Mars', longitude: 90 }).isApplying,
    null,
  );
  assert.equal(
    a.detectAspect({ name: 'Sun', longitude: 0 }, { name: 'Mars', longitude: 45 }),
    null,
  );
  assert.equal(a.findAllAspects([{ name: 'Sun', longitude: 0 }]).length, 0);
  assert.equal(a.AspectType.Conjunction, 'conjunction');
  assert.equal(a.AspectType.Opposition, 'opposition');
  // the Moon 2° before an exact square at 13°/day is applying (0.9.0 said separating)
  const moon = { name: 'Moon', longitude: 2, longitudeSpeed: 13 };
  const sat = { name: 'Saturn', longitude: 94, longitudeSpeed: 0.03 };
  assert.equal(a.detectAspect(moon, sat).isApplying, true);
  const f = a.formatAspect(
    a.detectAspect({ name: 'Sun', longitude: 0 }, { name: 'Mars', longitude: 121 }),
  );
  assert.ok(f.includes('Sun') && f.includes('△') && f.includes('%'));
});
