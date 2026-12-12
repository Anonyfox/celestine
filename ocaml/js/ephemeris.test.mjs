import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
import test from 'node:test';
import * as esm from 'celestine/ephemeris';
import * as main from '../../src/ephemeris/index.ts';

const cjs = createRequire(import.meta.url)('celestine/ephemeris');
const json = (path) => JSON.parse(readFileSync(new URL(path, import.meta.url), 'utf8'));
const reader = fileURLToPath(
  new URL('../../_build/default/ocaml/test/ephemeris_reader.exe', import.meta.url),
);
const events = json('../../src/events/__fixtures__/horizons-events.json');
const stations = json('../../src/events/__fixtures__/horizons-stations.json');
const budgets = json('../../budgets.json').precision;
const difference = (a, b) => ((a - b + 540) % 360) - 180;
const bodies = ['Sun', 'Mercury'];

for (const body of bodies)
  test(body + ' on native, ESM and CommonJS', () => {
    const name = 'get' + body + 'Position';
    const fixture = json(
      '../../src/ephemeris/__fixtures__/horizons/' + body.toLowerCase() + '.json',
    );
    assert.ok(fixture.rows.length >= budgets[body].minSamples);
    assert.ok(fixture.crosscheck_max_arcsec < 0.5);
    const inputs = [];
    const checks = [];
    function row(jd, speed = true, nutation = false) {
      inputs.push([jd, speed, nutation]);
      return inputs.length - 1;
    }
    for (const [jd, , lon, lat, au, lonTrue, latTrue] of fixture.rows) {
      const center = row(jd),
        fast = row(jd, false),
        apparent = row(jd, true, true);
      const before = row(jd - 0.001, false),
        after = row(jd + 0.001, false);
      checks.push((p, record, label) => {
        for (const i of [center, fast]) {
          record('longitude_as', difference(p[i].longitude, lon) * 3600);
          record('latitude_as', (p[i].latitude - lat) * 3600);
          record('distance_au', p[i].distance - au);
        }
        record('true_lon_as', difference(p[apparent].longitude, lonTrue) * 3600);
        record('true_lat_as', (p[apparent].latitude - latTrue) * 3600);
        // The new solar rate is analytic. At these JDs, adding and subtracting
        // 0.001 produces a span of 0.0020000003278 days. Legacy finite-stencil
        // models explicitly divide by their nominal span.
        const span = body === 'Sun' && label !== 'main' ? (jd + 0.001) - (jd - 0.001) : 0.002;
        const derivative = difference(p[after].longitude, p[before].longitude) / span;
        record('internal_rate_as_day', (p[center].longitudeSpeed - derivative) * 3600);
        assert.equal(p[fast].longitudeSpeed, 0);
      });
    }
    const crossings = events.filter((e) => e.body === body && e.kind === 'ingress');
    assert.ok(crossings.length >= 12);
    for (const e of crossings) {
      for (const [bracket, nutation] of [
        [e.bracketMean, false],
        [e.bracket, true],
      ]) {
        const [a, b, residualA, residualB] = bracket;
        const i = row((a + b) / 2, true, nutation);
        const rate = (residualB - residualA) / (b - a);
        checks.push((p, record) => {
          record('ingress_rate_as_day', (p[i].longitudeSpeed - rate) * 3600);
          assert.equal(p[i].isRetrograde, rate < 0);
        });
      }
    }
    const reversals = stations.filter((e) => e.body === body);
    if (body === 'Mercury')
      assert.ok(
        reversals.length >= 48 &&
          reversals.some((e) => e.type === 'direct') &&
          reversals.some((e) => e.type === 'retrograde'),
      );
    for (const e of reversals) {
      for (const [jd, nutation] of [
        [e.jdMean, false],
        [e.jd, true],
      ]) {
        const i = row(jd, true, nutation);
        const before = row(jd - 0.25, true, nutation),
          after = row(jd + 0.25, true, nutation);
        checks.push((p, record) => {
          record('station_rate_as_day', p[i].longitudeSpeed * 3600);
          assert.equal(p[before].isRetrograde, e.type === 'direct');
          assert.equal(p[after].isRetrograde, e.type === 'retrograde');
        });
      }
    }
    const output = execFileSync(reader, {
      input: inputs.map((args) => [body, ...args].join(' ')).join('\n') + '\n',
      encoding: 'utf8',
    });
    const native = output
      .trimEnd()
      .split('\n')
      .map((line) => {
        const [lon, lat, r, rate, retro] = line.split(' ');
        return {
          longitude: +lon,
          latitude: +lat,
          distance: +r,
          longitudeSpeed: +rate,
          isRetrograde: retro === 'true',
        };
      });
    assert.equal(native.length, inputs.length);
    const evaluate = (api) =>
      inputs.map(([jd, includeSpeed, includeNutation]) =>
        api[name](jd, { includeSpeed, includeNutation }),
      );
    const generated = evaluate(esm);
    assert.deepEqual(evaluate(cjs), generated);
    for (const [i, p] of generated.entries()) {
      const n = native[i];
      assert.ok(Math.abs(difference(p.longitude, n.longitude)) < 1e-8);
      assert.ok(
        Math.abs(p.latitude - n.latitude) < 1e-8 && Math.abs(p.distance - n.distance) < 1e-10,
      );
      assert.ok(Math.abs(p.longitudeSpeed - n.longitudeSpeed) < 1e-7);
      assert.equal(p.isRetrograde, n.isRetrograde);
    }
    for (const [label, positions] of [
      ['main', evaluate(main)],
      ['rewrite', generated],
      ['native', native],
    ]) {
      const maxima = {};
      for (const p of positions) {
        assert.ok(p.longitude >= 0 && p.longitude < 360);
        assert.equal(p.isRetrograde, p.longitudeSpeed < 0);
      }
      for (const check of checks)
        check(positions, (k, v) => {
          maxima[k] = Math.max(maxima[k] ?? 0, Math.abs(v));
        }, label);
      console.log(
        body,
        label,
        fixture.rows.length,
        'epochs,',
        crossings.length,
        'ingresses,',
        reversals.length,
        'stations',
        JSON.stringify(maxima),
      );
      assert.ok(
        maxima.longitude_as < budgets[body].lonArcsec &&
          maxima.latitude_as < budgets[body].latArcsec,
      );
      const solar = body === 'Sun';
      assert.ok(maxima.true_lon_as < (solar ? 0.38 : 1.08));
      assert.ok(maxima.true_lat_as < budgets[body].latArcsec);
      assert.ok(maxima.distance_au < (solar ? 6.5e-7 : 3.2e-6));
      assert.ok(maxima.internal_rate_as_day < 0.0002);
      assert.ok(maxima.ingress_rate_as_day < (solar ? 0.35 : 0.8));
      if (!solar) assert.ok(maxima.station_rate_as_day < 0.18);
    }
  });

test('public defaults, shared Earth epoch, wrap and compatibility options', () => {
  for (const api of [esm, cjs]) {
    const equinox = events.find((e) => e.kind === 'season' && e.angle === 0);
    const before = api.getSunPosition(equinox.jdMean - 0.01);
    const after = api.getSunPosition(equinox.jdMean + 0.01);
    assert.ok(before.longitude > 359 && after.longitude < 1);
    assert.ok(before.longitudeSpeed > 0 && after.longitudeSpeed > 0);
    const jd = 2451545;
    for (const body of bodies) {
      const f = api['get' + body + 'Position'];
      const shared = api.atTT(jd);
      const p = f(jd);
      assert.deepEqual(p, shared[body.toLowerCase()]());
      assert.deepEqual(p, f(jd, { includeLightTime: false, includeAberration: false }));
      assert.deepEqual(p, f(jd, { includeLightTime: true, includeAberration: true }));
      p.longitude = 0;
      assert.deepEqual(shared[body.toLowerCase()](), f(jd));
    }
  }
});

