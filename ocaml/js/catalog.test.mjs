import assert from 'node:assert/strict';
import test from 'node:test';
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
import * as api from 'celestine/ephemeris';

import * as mainPrecise from '../../src/precise/index.ts';
import * as main from '../../src/ephemeris/index.ts';

const cjs = createRequire(import.meta.url)('celestine/ephemeris');
const json = (path) => JSON.parse(readFileSync(new URL(path, import.meta.url)));
const fixtures = '../../src/ephemeris/__fixtures__/';
const budgets = json('../../budgets.json').precision;
const reader = fileURLToPath(
  new URL('../../_build/default/ocaml/test/ephemeris_reader.exe', import.meta.url),
);
const events = json('../../src/events/__fixtures__/horizons-events.json');
const stations = json('../../src/events/__fixtures__/horizons-stations.json');
const delta = (a, b) => ((a - b + 540) % 360) - 180;
const near = (x, limit, context) =>
  assert.ok(Math.abs(x) <= limit, context + ' ' + x + ' exceeds ' + limit);
function reference(body, jd, options) {
  const fitted = mainPrecise['get' + body + 'Position'];
  const { startJD, endJD } = mainPrecise.PRECISE_RANGE;
  return fitted && jd >= startJD && jd <= endJD
    ? fitted(jd, options)
    : main.getPosition(body, jd, options);
}
// These models intentionally diverge from legacy JS. Their direct
// Horizons checks below cover both equinoxes, range and instantaneous rate.
const independent = {
  Sun: { mean: [0.089, 0.024], truth: [0.164, 0.024], range: 6.46e-7 },
  Neptune: { mean: [0.0042, 0.0030], truth: [0.201, 0.2632], range: 99 / 149597870.7 },
  Pluto: { mean: [0.213, 0.133], truth: [0.298, 0.134], range: 2652 / 149597870.7 },
  Mercury: { mean: [0.72, 0.369], truth: [0.676, 0.368], range: 303 / 149597870.7 },
  Jupiter: { mean: [0.015, 0.005], truth: [0.16, 0.005], range: 638 / 149597870.7 },
  Moon: { mean: [0.8, 0.200], truth: [0.75, 0.200], range: 3.16e-7 },
  Venus: { mean: [0.141, 0.101], truth: [0.29, 0.144], range: 30 / 149597870.7 },
  Saturn: { mean: [0.012, 0.005], truth: [0.16, 0.005], range: 682 / 149597870.7 },
  Mars: { mean: [0.419, 0.082], truth: [0.323, 0.241], range: 185 / 149597870.7 },
};
function samples(body, rows, compareMain = !independent[body]) {
  const output = execFileSync(reader, {
    encoding: 'utf8',
    input: rows.map(([jd, s, n]) => [body, jd, s, n].join(' ')).join('\n') + '\n',
  });
  const native = output.trim().split('\n');
  assert.equal(native.length, rows.length);
  return rows.map(([jd, includeSpeed, includeNutation], i) => {
    const options = { includeSpeed, includeNutation };
    const p = api.getPosition(body, jd, options),
      baseline = reference(body, jd, options);
    const [lon, lat, r, speed, retro] = native[i].split(' ');
    near(delta(p.longitude, +lon), 1e-8, body + ' native longitude');
    near(p.latitude - lat, 1e-8, body + ' native latitude');
    near(p.distance - r, 1e-10, body + ' native distance');
    near(p.longitudeSpeed - speed, 3e-7, body + ' native speed');
    assert.equal(p.isRetrograde, retro === 'true');
    assert.deepEqual(cjs.getPosition(body, jd, options), p);
    if (compareMain)
      near(delta(p.longitude, baseline.longitude), 1e-7, body + ' main longitude');
    if (compareMain) near(p.latitude - baseline.latitude, 1e-8, body + ' main latitude');
    if (compareMain || body === 'Sun') near(p.distance - baseline.distance, 1e-9, body + ' main distance');
    if (includeSpeed && compareMain && (!includeNutation || p.distance !== 0))
      near(p.longitudeSpeed - baseline.longitudeSpeed, 3e-7, body + ' main speed');
    if (!includeSpeed) assert.equal(p.longitudeSpeed, 0);
    assert.equal(p.isRetrograde, p.longitudeSpeed < 0);
    return p;
  });
}
for (const [body, budget] of Object.entries(budgets))
  test(body + ' Horizons catalog position and velocity', () => {
    const rows = json(fixtures + 'horizons/' + body.toLowerCase() + '.json').rows;
    assert.ok(rows.length >= budget.minSamples);
    const inp = rows.flatMap(([jd]) => [
      [jd, true, false],
      [jd, false, false],
      [jd, true, true],
    ]);
    const positions = samples(body, inp);
    let longitude = 0,
      latitude = 0;
    const deflected = json('../test/accuracy/giant-centres.json').bodies[body]?.rows;
    if (deflected) assert.deepEqual(deflected.map(row => row[0]), rows.map(row => row[0]));
    rows.forEach(([jd, , lon, lat, au, lonTrue, latTrue], i) => {
      if (deflected) [, lon, lat] = deflected[i];
      const apparent = positions[3 * i + 2];
      const baseline = reference(body, jd, { includeNutation: true });
      near(
        delta(apparent.longitude, lonTrue),
        independent[body]
          ? independent[body].truth[0] / 3600
          : Math.abs(delta(baseline.longitude, lonTrue)) + 1e-8,
        body + ' true longitude',
      );
      near(
        apparent.latitude - latTrue,
        independent[body]
          ? independent[body].truth[1] / 3600
          : Math.abs(baseline.latitude - latTrue) + 1e-8,
        body + ' true latitude',
      );
      near(
        apparent.distance - au,
        independent[body] ? independent[body].range : Math.abs(baseline.distance - au) + 1e-9,
        body + ' range',
      );

      for (const p of positions.slice(3 * i, 3 * i + 2)) {
        longitude = Math.max(longitude, Math.abs(delta(p.longitude, lon)) * 3600);
        latitude = Math.max(latitude, Math.abs(p.latitude - lat) * 3600);
      }
    });
    near(
      longitude,
      independent[body] ? independent[body].mean[0] : body === 'Chiron' ? 0.403 : budget.lonArcsec,
      body,
    );
    near(
      latitude,
      independent[body] ? independent[body].mean[1] : body === 'Chiron' ? 0.438 : budget.latArcsec,
      body,
    );
    const brackets = events
      .filter((e) => e.kind === 'ingress' && e.body === body)
      .flatMap((e) =>
        [
          [e.bracket, false],
          [e.bracketMean, true],
        ].map(([[a, b, x, y], mean]) => [(a + b) / 2, true, !mean, (y - x) / (b - a)]),
      );
    // The short Q31 ingress brackets quantize the Venus rate by up to
    // half an arcsecond/day. Use higher-resolution Horizons differences at
    // the same 24 midpoints; the legacy comparison still runs below.
    const refs =
      body === 'Venus'
        ? json('../test/accuracy/barycentric.json').venusIngressRates.map(([jd, nut, v]) => {
            assert.ok(brackets.some(([t, , n]) => t === jd && n === nut));
            return [jd, true, nut, v];
          })
        : brackets;
    const extrema = stations
      .filter((e) => e.body === body)
      .flatMap((e) =>
        [
          [e.jd, true],
          [e.jdMean, false],
        ].map(([jd, n]) => ({ jd, n, type: e.type })),
      );
    const stationLimits = {
      Mercury: 0.17,
      Venus: 0.044,
      Mars: 0.075,
      Jupiter: 0.048,
      Saturn: 0.028,
      Uranus: 0.012,
      Neptune: 0.0114,
      Pluto: 0.075,
    };
    if (stationLimits[body]) assert.equal(extrema.length, body === 'Mercury' ? 96 : 32);
    let rate = 0,
      oldRate = 0,
      station = 0;
    if (refs.length) {
      assert.equal(refs.length, 24);
      const ps = samples(body, refs);
      refs.forEach(([jd, , nut, expected], i) => {
        rate = Math.max(rate, Math.abs(ps[i].longitudeSpeed - expected) * 3600);
        oldRate = Math.max(
          oldRate,
          Math.abs(main.getPosition(body, jd, { includeNutation: nut }).longitudeSpeed - expected) *
            3600,
        );
      });
      near(rate, oldRate + 0.001, body + ' ingress versus baseline');
      if (body === 'Venus') near(rate, 0.016, 'instantaneous Venus speed');
      if (body === 'Moon') near(rate, 0.5, 'instantaneous lunar speed');
    }
    if (extrema.length) {
      const ps = samples(
        body,
        extrema.flatMap(({ jd, n }) => [
          [jd, true, n],
          [jd - 0.25, true, n],
          [jd + 0.25, true, n],
        ]),
      );
      extrema.forEach(({ type }, i) => {
        station = Math.max(station, Math.abs(ps[3 * i].longitudeSpeed) * 3600);
        assert.equal(ps[3 * i + 1].isRetrograde, type === 'direct');
        assert.equal(ps[3 * i + 2].isRetrograde, type === 'retrograde');
      });
    }
    if (stationLimits[body]) near(station, stationLimits[body], body + ' station residual');
    console.log(
      'Horizons',
      body,
      rows.length,
      'position arcsec',
      longitude.toFixed(4),
      latitude.toFixed(4),
      'ingress arcsec/day main/rewrite',
      oldRate.toFixed(3),
      rate.toFixed(3),
      'stations/count',
      station.toFixed(3),
      extrema.length / 2,
    );
  });
for (const body of ['Ceres', 'Pallas', 'Juno', 'Vesta'])
  test(body + ' held-out true-equinox Horizons observations', () => {
    const fixture = json(fixtures + 'asteroid-heldout/' + body.toLowerCase() + '.json');
    for (const span of ['2000-2050', '1800-2200']) {
      const rows = fixture[span];
      assert.ok(rows.length >= 100);
      const positions = samples(
        body,
        rows.map(([jd]) => [jd, true, true]),
      );
      const errors = rows.map(
        ([, lon, lat], i) =>
          60 *
          Math.hypot(
            delta(positions[i].longitude, lon) * Math.cos((lat * Math.PI) / 180),
            positions[i].latitude - lat,
          ),
      );
      const max = Math.max(...errors),
        rms = Math.sqrt(errors.reduce((a, x) => a + x * x, 0) / errors.length);
      near(max, 1 / 60, body);
      near(rms, 0.006, body);
      console.log(
        'Held-out',
        body,
        span,
        rows.length,
        'arcmin max/RMS',
        max.toFixed(3),
        rms.toFixed(3),
      );
    }
  });
test('lunar points against ERFA and the existing point models', () => {
  const rows = json(fixtures + 'horizons-node/erfa-node.json').rows;
  assert.ok(rows.length >= 61);
  for (const body of [
    'NorthNode',
    'SouthNode',
    'TrueNorthNode',
    'TrueSouthNode',
    'Lilith',
    'TrueLilith',
  ]) {
    const ps = samples(
      body,
      rows.flatMap(({ jd }) => [
        [jd, true, false],
        [jd, false, true],
        [jd, true, true],
      ]),
    );
    if (body === 'NorthNode' || body === 'TrueNorthNode') {
      const max = Math.max(
        ...rows.map(
          (row, i) =>
            Math.abs(
              delta(ps[i * 3].longitude, body === 'NorthNode' ? row.meanNode : row.osculatingNode),
            ) * 3600,
        ),
      );
      console.log('Node', body, rows.length, 'arcsec', max.toFixed(4));
      const mainMax = Math.max(
        ...rows.map(
          (row) =>
            Math.abs(
              delta(
                main.getPosition(body, row.jd).longitude,
                body === 'NorthNode' ? row.meanNode : row.osculatingNode,
              ),
            ) * 3600,
        ),
      );
      near(max, mainMax + 1e-6, body + ' versus measured main node error');
    }
  }
});
test('full catalog, default order, named calls and batch selection', () => {
  assert.deepEqual(Object.keys(api.CelestialBody).sort(), Object.keys(main.CelestialBody).sort());
  assert.deepEqual(api.DEFAULT_BODIES, main.DEFAULT_BODIES);
  const bodies = Object.values(api.CelestialBody);
  for (const mod of [api, cjs]) {
    assert.deepEqual([...mod.getAllPositions(2451545).keys()], main.DEFAULT_BODIES);
    for (const options of [{}, { includeSpeed: false }, { includeNutation: true }]) {
      const ps = mod.getAllPositions(2451545, bodies, options);
      assert.deepEqual([...ps.keys()], bodies);
      for (const body of bodies) {
        const p = mod.getPosition(body, 2451545, options);
        assert.deepEqual(ps.get(body), p);
        if (mod['get' + body + 'Position'])
          assert.deepEqual(mod['get' + body + 'Position'](2451545, options), p);
      }
    }
    assert.equal(mod.getAllPositions(2451545, []).size, 0);
    assert.equal(mod.getAllPositions(2451545, ['Moon', 'Moon']).size, 1);
    assert.throws(() => mod.getPosition('Other', 2451545), /Unknown celestial body/);
    assert.throws(() => mod.getAllPositions(2451545, ['Moon', 'Other']), /Unknown celestial body/);
    assert.deepEqual(mod.getNorthNode(2451545), mod.getTrueNode(2451545));
    assert.deepEqual(mod.getLilith(2451545), mod.getMeanLilith(2451545));
  }
});
for (const body of ['Chiron', 'Ceres', 'Pallas', 'Juno', 'Vesta'])
  test(body + ' precise fitted model', () => {
    const f = api['get' + body + 'Position'],
      ref = mainPrecise['get' + body + 'Position'];
    const common = cjs['get' + body + 'Position'];
    const sets = ['obs400', 'obs100-2000-2050', 'obs60-2020-2030'].flatMap(
      (prefix) =>
        json('../../scripts/chiron/holdout/' + prefix + '-' + body.toLowerCase() + '.json').rows,
    );
    assert.equal(sets.length, 560);
    const input = sets.map(([jd]) => [body, jd, true, true].join(' ')).join('\n') + '\n';
    const native = execFileSync(reader, { input, encoding: 'utf8' }).trim().split('\n');
    let max = 0,
      baselineMax = 0;
    sets.forEach(([jd, lon, lat], i) => {
      const p = f(jd, { includeNutation: true }),
        base = ref(jd, { includeNutation: true });
      const next = f(jd + 0.001, { includeSpeed: false, includeNutation: true });
      const previous = f(jd - 0.001, { includeSpeed: false, includeNutation: true });
      near(
        p.longitudeSpeed - delta(next.longitude, previous.longitude) / 0.002,
        2e-7,
        body + ' centered speed',
      );
      const error = (p) =>
        Math.hypot(delta(p.longitude, lon) * Math.cos((lat * Math.PI) / 180), p.latitude - lat) *
        3600;
      max = Math.max(max, error(p));
      baselineMax = Math.max(baselineMax, error(base));
      const [l, b, r, v, retro] = native[i].split(' ');
      near(delta(p.longitude, +l), 1e-8, body);
      near(p.latitude - b, 1e-8, body);
      near(p.distance - r, 1e-9, body);
      near(p.longitudeSpeed - v, 3e-7, body);
      assert.equal(p.isRetrograde, retro === 'true');
      near(delta(p.longitude, base.longitude), 1e-8, body);
      near(p.latitude - base.latitude, 1e-8, body);
      near(p.distance - base.distance, 1e-9, body);
      near(p.longitudeSpeed - base.longitudeSpeed, 3e-7, body);
    });
    near(max, 1, body);
    console.log(
      'Precise',
      body,
      sets.length,
      'arcsec max main/rewrite',
      baselineMax.toFixed(5),
      max.toFixed(5),
    );
    const { startJD, endJD } = mainPrecise.PRECISE_RANGE;
    for (const jd of [startJD, 2451545, endJD]) {
      assert.deepEqual(common(jd), f(jd));
      assert.equal(f(jd, { includeSpeed: false }).longitudeSpeed, 0);
    }
    for (const jd of [startJD - 1e-6, startJD, endJD, endJD + 1e-6]) {
      const [p] = samples(body, [[jd, true, false]], jd >= startJD && jd <= endJD);
      assert.deepEqual(p, f(jd));
      assert.deepEqual(api.getAllPositions(jd, [body]).get(body), p);
    }
  });

test('mean and osculating lunar apogee against the four Swiss Ephemeris reference dates', () => {
  // Same Swiss Ephemeris 2.10.03 samples as src/ephemeris/lilith.test.ts.
  const refs = [
    [2451545, 263.464333, 252.979401],
    [2448724.5, 309.035983, 331.957929],
    [2440587.5, 122.76481, 132.078391],
    [2459580.5, 78.460729, 91.800051],
  ];
  for (const [i, body] of ['Lilith', 'TrueLilith'].entries()) {
    const ps = samples(
      body,
      refs.map(([jd]) => [jd, true, false]),
    );
    const max = Math.max(...ps.map((p, j) => Math.abs(delta(p.longitude, refs[j][i + 1]))));
    const baseline = Math.max(
      ...refs.map((row) => Math.abs(delta(main.getPosition(body, row[0]).longitude, row[i + 1]))),
    );
    near(max, baseline + 1e-8, body);
    console.log('Apogee', body, 'max degrees', max.toFixed(5));
  }
});

test('ephemeris is the single public body entry', async () => {
  assert.ok(!('precise' in api) && !('precise' in cjs));
  await assert.rejects(import('celestine/precise'), { code: 'ERR_PACKAGE_PATH_NOT_EXPORTED' });
  assert.throws(() => createRequire(import.meta.url)('celestine/precise'), {
    code: 'ERR_PACKAGE_PATH_NOT_EXPORTED',
  });
});
import './astronomy.test.mjs';
import './houses.test.mjs';
import './aspects.test.mjs';

test('named node adapters and catalogue entries share the same opposite longitude', () => {
  for (const jd of [2378497, 2415020, 2451545, 2460000, 2524594]) {
    for (const [get, n, s] of [
      [api.getMeanNode, 'NorthNode', 'SouthNode'],
      [api.getTrueNode, 'TrueNorthNode', 'TrueSouthNode'],
    ]) {
      const pair = get(jd);
      assert.equal(pair.northNode, api.getPosition(n, jd).longitude);
      assert.equal(pair.southNode, api.getPosition(s, jd).longitude);
      assert.ok(pair.southNode >= 0 && pair.southNode < 360);
    }
  }
});
import './ownership.test.mjs';

test('harmonic reductions and fallbacks match platform trig on the generated JS path', async () => {
  await import(
    '../../_build/default/ocaml/test/harmonic_accuracy/generated/ocaml/test/harmonic_accuracy/accuracy.js'
  );
});
import './foundations.test.mjs';
import './natal.test.mjs';

test('independent all-body positions, ranges and velocities on both targets', async () => {
  const { catalogErrors } = await import('./audit-accuracy.mjs');
  const limits = {
    Sun: [0.241, 0.114, 121.0, 0.0159],
    Moon: [0.583, 0.204, 0.162, 0.152],
    Mercury: [0.286, 0.134, 91, 0.043],
    Venus: [0.137, 0.067, 22.86, 0.0133],
    Mars: [0.362, 0.049, 76.72, 0.003],
    Jupiter: [0.366, 0.19, 340, 0.0574],
    Saturn: [0.169, 0.089, 603, 0.0185],
    Uranus: [3.26, 0.425, 14700.0, 0.00282],
    Neptune: [0.0022, 0.002, 100, 0.00017],
    PlutoFuture: [0.133, 0.089, 2817, 0.0744],
    Pluto: [0.183, 0.093, 2695, 0.0701],
    Chiron: [0.526, 0.269, 13100.0, 0.0199],
    Ceres: [0.44, 0.412, 1220.0, 0.0201],
    Pallas: [0.316, 0.47, 646.0, 0.0233],
    Juno: [0.438, 0.42, 536.0, 0.0169],
    Vesta: [0.384, 0.323, 1120.0, 0.00933],
  };
  const errors = catalogErrors();
  assert.deepEqual(Object.keys(errors).sort(), Object.keys(limits).sort());
  for (const [body, { max, worst }] of Object.entries(errors))
    max.forEach((value, i) =>
      near(value, limits[body][i], body + ' quantity ' + i + ' at TT ' + worst[i]),
    );
});

test('osculating plane and apsis against inertial DE441 Moon states', () => {
  const { rows } = json('../test/accuracy/lunar-orbit.json');
  assert.equal(rows.length, 34);
  const native = execFileSync(reader, {
    input: rows.map(([t]) => 'orbit ' + t).join('\n') + '\n',
    encoding: 'utf8',
  })
    .trim()
    .split('\n');
  rows.forEach(([t, n, a], i) => {
    const p = api.lunarOrbit(t);
    for (const [node, apogee] of [[p.ascendingNode, p.apogee], native[i].split(' ').map(Number)]) {
      near(delta(node, n) * 3600, 3.64, 'DE441 osculating node at ' + t);
      near(delta(apogee, a) * 3600, 38.87, 'DE441 osculating apogee at ' + t);
    }
  });
});

test('original Venus and Mars worst epochs retain their individual Horizons improvements', () => {
  const { bodies } = json('../test/accuracy/catalog.json');
  for (const [body, tt, field, limit] of [
    ['Venus', 2446782.7127802996, 'longitude', 0.011],
    ['Venus', 2446782.7127802996, 'distance', 12.4],
    ['Mars', 2495026.7541705235, 'longitude', 0.197],
    ['Mars', 2408207.2398623982, 'distance', 45.86],
  ]) {
    const [, lon, , au] = bodies[body].rows.find(([jd]) => jd === tt);
    const [p] = samples(body, [[tt, true, false]]);
    near(
      field === 'distance' ? (p.distance - au) * 149597870.7 : delta(p.longitude, lon) * 3600,
      limit,
      body + ' ' + field + ' at TT ' + tt,
    );
  }
});

test('barycentric acceleration agrees with direct Fourier derivatives across every interval', async () => {
  await import(
    '../../_build/default/ocaml/test/barycentric_accuracy/generated/ocaml/test/barycentric_accuracy/accuracy.js'
  );
});
import './barycentric-state.test.mjs';
import './event-timing.test.mjs';
import './horizon-events.test.mjs';
import './progression-chart.test.mjs';
import './intervals.test.mjs';
import './progressed-events.test.mjs';
import './progressed-angles.test.mjs';
import './retrograde-progress.test.mjs';

test('continuous small-body trajectories against independent geocentric Horizons states', () => {
  const fixtures = json('../test/accuracy/small-body-boundaries.json');
  const limits = {
    Chiron: [0.75, 17720, 0.24], Ceres: [0.60, 1815, 0.11],
    Pallas: [0.61, 536, 0.30], Juno: [0.45, 663, 0.19], Vesta: [0.68, 1035, 0.05],
  };
  for (const [body, [angle, km, rate]] of Object.entries(limits)) {
    const rows = fixtures[body];
    assert.equal(rows.length, 80);
    const positions = samples(body, rows.map(([jd]) => [jd, true, false]), false);
    rows.forEach(([jd, lon, lat, au, speed], i) => {
      const p = positions[i], rad = Math.PI / 180;
      const chord = Math.sin((p.latitude - lat) * rad / 2) ** 2
        + Math.cos(lat * rad) * Math.cos(p.latitude * rad)
        * Math.sin(delta(p.longitude, lon) * rad / 2) ** 2;
      const label = body + ' at TT ' + jd;
      near(7200 * Math.asin(Math.sqrt(chord)) / rad, angle, label);
      near((p.distance - au) * 149597870.7, km, label + ' km');
      near((p.longitudeSpeed - speed) * 3600, rate, label + ' arcsec/day');
    });
  }
});

test('fitted small bodies preserve the source segment boundaries in both runtimes', async () => {
  for (const body of ['Chiron', 'Ceres', 'Pallas', 'Juno', 'Vesta']) {
    const source = await import('../../src/precise/' + body.toLowerCase() + '-data.ts');
    const { data, degrees, start, grain } = source[body.toUpperCase() + '_CHEBYSHEV'];
    // Read only segment lengths from the original TS distribution. Visit
    // dates in reverse order so a cache cannot rely on sequential queries.
    const width = 4 + degrees.reduce((s, d) => s + d, 0);
    const rows = [];
    let jd = start,
      column = 0,
      units = 0,
      place = 1;
    for (const c of data) {
      const n = c.charCodeAt(0);
      if (column === 0) units += (n - (n >= 93 ? 93 : 48)) * place;
      if (n < 93) {
        place *= 32;
      } else {
        if (column === 0) {
          for (const dt of [-0.01, 0, 0.01, 0.1]) {
            if (
              jd + dt >= mainPrecise.PRECISE_RANGE.startJD &&
              jd + dt <= mainPrecise.PRECISE_RANGE.endJD
            )
              rows.push([jd + dt, true, false]);
          }
          jd += (units / 2) * grain;
        }
        column = (column + 1) % width;
        units = 0;
        place = 1;
      }
    }
    assert.equal(column, 0);
    assert.ok(rows.length > 40);
    samples(body, rows.reverse());
  }
});

test('Neptune centre motion, window joins, and return to the legacy orbit', () => {
  const f = json('../test/accuracy/neptune-motion.json');
  for (const [part, count, id, limits] of [
    [f.body, 107, '899', [0.003, 0.0021, 50, 0.00021]],
    [f.margins, 12, '8', [4.57, 0.265, 12400, 0.022]],
  ]) {
    assert.equal(part.id, id);
    assert.equal(part.rows.length, count);
    assert.equal(new Set(part.rows.map((row) => row[0])).size, count);
    const points = samples(
      'Neptune',
      part.rows.map(([tt]) => [tt, true, false]),
    );
    for (const [i, [tt, l, b, r, s]] of part.rows.entries()) {
      const p = points[i];
      const errors = [
        3600 * delta(p.longitude, l),
        3600 * (p.latitude - b),
        149597870.7 * (p.distance - r),
        3600 * (p.longitudeSpeed - s),
      ];
      errors.forEach((value, k) =>
        near(value, limits[k], 'Neptune ' + id + ' component ' + k + ' at TT ' + tt),
      );
    }
  }
  const joins = Array.from({ length: 9 }, (_, i) => ((i - 4) * 0.201) / 4);
  for (const u of [...joins, -0.2, 0.2]) {
    const tt = 2451545 + 365250 * u,
      h = 0.01,
      at = (t) => api.getNeptunePosition(t, { includeSpeed: false });
    const p = api.getNeptunePosition(tt);
    const numeric = delta(at(tt + h).longitude, at(tt - h).longitude) / (tt + h - (tt - h));
    near((p.longitudeSpeed - numeric) * 3600, 0.0001, 'Neptune join velocity');
    near(
      delta(at(tt + 2 ** -31).longitude, at(tt - 2 ** -31).longitude) * 3600,
      0.00001,
      'Neptune join longitude',
    );
  }
  for (const t of [2300000, 2378128, 2524962, 2600000]) {
    const p = api.getNeptunePosition(t),
      q = main.getNeptunePosition(t);
    near(delta(p.longitude, q.longitude), 1e-7, 'Neptune fallback longitude');
    near(p.latitude - q.latitude, 1e-8, 'Neptune fallback latitude');
    near(p.distance - q.distance, 1e-9, 'Neptune fallback radius');
    near(p.longitudeSpeed - q.longitudeSpeed, 3e-7, 'Neptune fallback rate');
  }
});

test('apparent barycentric speeds differentiate the complete public trajectory', () => {
  // Binary-exact day offsets avoid loss of precision when added to a large JD.
  // Richardson extrapolation cancels the leading central-difference error.
  const h = 1 / 32;
  const tolerances = { Venus: 3.2e-8, Mars: 5e-9, Saturn: 1e-10, Neptune: 2e-8 };
  for (const [body, tolerance] of Object.entries(tolerances)) {
    for (const includeNutation of [false, true]) {
      const options = { includeSpeed: false, includeNutation };
      const longitude = (t) => api.getPosition(body, t, options).longitude;
      for (let i = 0; i < 512; i++) {
        const tt = 2378497 + (146097 * i) / 511;
        const narrow = delta(longitude(tt + h), longitude(tt - h)) / (2 * h);
        const wide = delta(longitude(tt + 2 * h), longitude(tt - 2 * h)) / (4 * h);
        let reference = (4 * narrow - wide) / 3;
        if (body === 'Saturn') {
          // A grazing solar ray has measurable fourth-order truncation error
          // at this cadence. Cancel it with a third, binary-exact spacing.
          const fine = delta(longitude(tt + h / 2), longitude(tt - h / 2)) / h;
          reference = (16 * ((4 * fine - narrow) / 3) - reference) / 15;
        }
        const speed = api.getPosition(body, tt, { includeNutation }).longitudeSpeed;
        near(speed - reference, tolerance, body + ' instantaneous apparent rate at TT ' + tt);
      }
    }
  }
});
import './approaches.test.mjs';
