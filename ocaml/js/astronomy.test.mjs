import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import assert from 'node:assert/strict';
import test from 'node:test';
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import * as E from 'celestine/events';
import * as P from 'celestine/ephemeris';
import * as C from 'celestine/chart';
import * as G from 'celestine/progressions';
import * as Z from 'celestine/zodiac';
import * as T from 'celestine/time';
const fixture = (name) =>
  JSON.parse(
    readFileSync(new URL('../../src/events/__fixtures__/' + name + '.json', import.meta.url)),
  );
test('every USNO phase and season from 1900 through 2100', () => {
  for (const [name, find, count] of [
    ['phases', E.findLunarPhases, 9945],
    ['seasons', E.findSeasons, 804],
  ]) {
    let max = 0,
      n = 0;
    for (const [year, rows] of Object.entries(fixture('usno-' + name))) {
      const jan = (y) => T.toTT(Date.UTC(y, 0, 1) / 86400000 + 2440587.5);
      const events = find(jan(+year), jan(+year + 1));
      assert.equal(events.length, rows.length, year);
      rows.forEach(([ut, index], i) => {
        const e = events[i];
        assert.equal(e.target, index * 90);
        max = Math.max(max, Math.abs(e.jdUT - ut) * 86400);
        n++;
      });
    }
    console.log(name, n, 'max seconds vs rounded UT', max);
    assert.equal(n, count);
    assert.ok(max < 60);
  }
});
test('NASA global eclipses, local contacts and visibility', () => {
  const rows = fixture('nasa-eclipses-2026-2028').events;
  const events = E.findEclipses(2461041.5, 2462137.5);
  assert.equal(events.length, 14);
  let maxTime = 0,
    maxLocal = 0;
  rows.forEach((r, i) => {
    const e = events[i];
    assert.equal(e.kind.toLowerCase(), r.kind);
    assert.equal(e.classification, r.type);
    maxTime = Math.max(maxTime, 86400 * Math.abs(e.jd - r.jd));
    assert.ok(Math.abs(e.gamma - r.gamma) < 0.0003);
    if (r.kind === 'solar') assert.ok(Math.abs(e.magnitude - r.magnitude) < 0.000025);
  });
  assert.ok(maxTime < 11);
  for (const c of fixture('nasa-solar-local-2026').cities) {
    const l = E.getSolarEclipseLocal(events[2].jd, c.observer);
    assert.equal(l.classification, c.localType, c.name);
    assert.equal(l.visible, true);
    assert.ok(Math.abs(l.obscuration - c.obscuration) < 0.01);
    for (const [key, p] of [
      ['partialBegin', l.partial?.[0]],
      ['partialEnd', l.partial?.[1]],
      ['centralBegin', l.central?.[0]],
      ['centralEnd', l.central?.[1]],
      ['maximum', l.maximum],
    ]) {
      if (key === 'partialEnd' && c.endsAfterSunset) {
        assert.ok(p.altitude < 0);
        continue;
      }
      if (!c[key]) {
        if (key !== 'maximum') assert.equal(p, undefined);
        continue;
      }
      const [h, m] = c[key].split(':').map(Number);
      const expected = Date.UTC(2026, 7, 12, h - c.utcOffset, m) / 86400000 + 2440587.5;
      maxLocal = Math.max(maxLocal, Math.abs(expected - p.jdUT) * 86400);
    }
  }
  assert.ok(maxLocal < 90);
  console.log('NASA max seconds global/local', maxTime, maxLocal);
  const hon = E.getLunarEclipseLocal(events[1].jd, { latitude: 21.3, longitude: -157.85 });
  const ber = E.getLunarEclipseLocal(events[1].jd, { latitude: 52.52, longitude: 13.4 });
  assert.ok(hon.visibleUmbral && !ber.visibleUmbral);
  assert.equal(hon.total[0].jd, ber.total[0].jd);
});
test('all body epochs and continuous small-body crossings', () => {
  for (const b of Object.values(P.CelestialBody))
    assert.deepEqual(P.atTT(2451545).position(b), P.getPosition(b, 2451545));
  for (const b of ['Chiron', 'Ceres', 'Pallas', 'Juno', 'Vesta'])
    for (const t of [2305449.5, 2378497, 2524594, 2634164.5]) {
      const a = t - 0.0001,
        z = t + 0.0001,
        l = P.getPosition(b, a).longitude,
        r = P.getPosition(b, z).longitude,
        angle = l + (((r - l + 540) % 360) - 180) / 2;
      const hits = E.findCrossings(b, [angle], a, z);
      assert.equal(hits.length, 1, b + " at " + t);
      assert.ok(Math.abs(hits[0].jd - t) < 1e-6);
      assert.deepEqual(E.findStations(b, a, z), []);
    }
  const error = Math.max(
    ...fixture('illumination').map(([t, f]) => Math.abs(P.getMoonPhase(t).illumination - f)),
  );
  console.log('illumination max percentage points', 100 * error);
  assert.ok(error < 0.000041);
});
test('civil chart and symbolic dates consume TT positions in both package formats', () => {
  const req = createRequire(import.meta.url);
  for (const [prog, chart] of [
    [G, C],
    [req('celestine/progressions'), req('celestine/chart')],
  ]) {
    const birth = 2415020.5,
      target = birth + 3652.5;
    const snapshot = chart.chartSnapshot(birth, { latitude: 48, longitude: 9 });
    assert.equal(snapshot.planets.length, 10);
    assert.equal(snapshot.tt, T.toTT(birth));
    for (const p of snapshot.planets) {
      assert.deepEqual(p.position, P.getPosition(p.body, snapshot.tt));
      assert.equal(p.sign, Z.signName(p.position.longitude));
    }
    for (const [method, days] of [
      ['Secondary', 10],
      ['Minor', 273.21582],
      ['Tertiary', 120],
      ['SolarArc', 10],
    ]) {
      const t = prog.symbolicDate(method, birth, target);
      assert.equal(t, birth + days);
      const p = prog.getProgressedPositions(method, birth, target, ['Moon'])[0],
        n = P.getMoonPosition(T.toTT(birth));
      assert.equal(p.natalLongitude, n.longitude);
      if (method !== 'SolarArc') {
        const m = P.getMoonPosition(T.toTT(t));
        assert.equal(p.longitude, m.longitude);
        assert.equal(p.degreesPerSymbolicDay, m.longitudeSpeed);
      } else {
        const arc =
          P.getSunPosition(T.toTT(t)).longitude - P.getSunPosition(T.toTT(birth)).longitude;
        assert.ok(Math.abs(p.longitude - ((n.longitude + arc + 360) % 360)) < 1e-10);
      }
    }
  }
});
test('instantaneous osculating lunar orbit against independent references', () => {
  const rows = JSON.parse(
    readFileSync(
      new URL('../../src/ephemeris/__fixtures__/horizons-node/erfa-node.json', import.meta.url),
    ),
  ).rows;
  const delta = (a, b) => Math.abs(((a - b + 540) % 360) - 180);
  const node = Math.max(
    ...rows.map((r) => delta(P.lunarOrbit(r.jd).ascendingNode, r.osculatingNode)),
  );
  const apogee = Math.max(
    ...[
      [2451545, 252.979401],
      [2448724.5, 331.957929],
      [2440587.5, 132.078391],
      [2459580.5, 91.800051],
    ].map(([jd, ref]) => delta(P.lunarOrbit(jd).apogee, ref)),
  );
  assert.ok(node < 0.006 && apogee < 0.067);
  console.log('osculating node/apogee max degrees', node, apogee);
});
test('Horizons crossings and stationary longitudes in their published frames', () => {
  const ingress = {
    Sun: 0.32,
    Moon: 7,
    Mercury: 0.4,
    Venus: 0.55,
    Mars: 1.3,
    Jupiter: 1.35,
    Saturn: 0.8,
    Uranus: 2.25,
    Neptune: 2.75,
    Pluto: 3.3,
  };
  const aspect = { Moon: 10, Sun: 20, Mercury: 60, Mars: 75, Jupiter: 410 };
  const limits = {
    Mercury: 60,
    Venus: 30,
    Mars: 150,
    Jupiter: 400,
    Saturn: 480,
    Uranus: 360,
    Neptune: 600,
    Pluto: 4200,
  };
  const delta = (a, b) => Math.abs(((a - b + 540) % 360) - 180);
  for (const r of fixture('horizons-events')) {
    for (const [jd, nut] of [
      [r.jd, true],
      ...(r.jdMean === undefined ? [] : [[r.jdMean, false]]),
    ]) {
      const [a, b] = [jd - 0.2, jd + 0.2];
      const options = { includeNutation: nut, relativeTo: r.targetBody };
      const result =
        r.kind === 'ingress'
          ? E.findSignIngresses(r.body, a, b, options)
          : E.findCrossings(r.body, [(r.fixed ?? 0) + r.angle], a, b, options);
      assert.equal(result.length, 1, JSON.stringify(r));
      const dt = Math.abs(result[0].jd - jd);
      if (r.kind === 'ingress')
        assert.ok(dt * Math.abs(P.getPosition(r.body, jd).longitudeSpeed) * 3600 < ingress[r.body]);
      else
        assert.ok(
          dt * 86400 < (r.kind === 'phase' ? 17 : r.kind === 'season' ? 11 : aspect[r.body]),
          JSON.stringify(r),
        );
    }
  }
  for (const r of fixture('horizons-stations')) {
    const found = E.findStations(r.body, r.jd - 10, r.jd + 10, { includeNutation: true });
    assert.equal(found.length, 1);
    const [s] = found;
    assert.equal(s.retrograde, r.type === 'retrograde');
    assert.ok(Math.abs(s.jd - r.jd) * 86400 < limits[r.body]);
    assert.ok(delta(s.target, r.longitude) * 3600 < 4);
  }
});
import { houseAngles } from 'celestine/houses';
test('ERFA house angles and solar-arc phase invariance', () => {
  const rows = JSON.parse(
    readFileSync(new URL('../../src/houses/__fixtures__/erfa-angles.json', import.meta.url)),
  ).rows;
  let max = 0;
  for (const r of rows) {
    const a = houseAngles(r.jd, r);
    for (const field of ['midheaven', 'ascendant'])
      max = Math.max(max, Math.abs(((a[field] - r[field] + 540) % 360) - 180) * 3600);
  }
  console.log('ERFA angles max arcseconds', max);
  assert.ok(max < 0.02);
  assert.deepEqual(
    G.getProgressedMoonPhase('SolarArc', 2451545, 2461545),
    P.getMoonPhase(T.toTT(2451545)),
  );
  assert.throws(() => P.observeBody('TrueLilith', 2451545, { latitude: 0, longitude: 0 }));
});

test('all 56 NASA eclipse epochs, classifications and shadow magnitudes', () => {
  const rows = fixture('nasa-eclipses').events;
  const events = E.findEclipses(rows[0].jd - 1, rows.at(-1).jd + 1);
  const root = fileURLToPath(new URL('../..', import.meta.url));
  execFileSync('dune', ['build', 'ocaml/test/ephemeris_reader.exe'], { cwd: root });
  const native = execFileSync(root + '/_build/default/ocaml/test/ephemeris_reader.exe', {
    input: 'eclipses ' + (rows[0].jd - 1) + ' ' + (rows.at(-1).jd + 1) + '\n',
    encoding: 'utf8',
  })
    .trim()
    .split('\n');
  assert.equal(native.length, rows.length);
  assert.equal(rows.length, 56);
  assert.equal(events.length, rows.length);
  for (const [i, r] of rows.entries()) {
    const e = events[i];
    const [jd, kind, type, gamma, magnitude] = native[i].split(' ');
    assert.equal(kind, r.kind);
    assert.equal(type, r.type);
    assert.ok(Math.abs(+jd - r.jd) * 86400 < 10.1 && Math.abs(+gamma - r.gamma) < 0.000095, r.date);
    const nativeRef =
      r.kind === 'solar'
        ? r.magnitude
        : r.type === 'penumbral'
          ? r.penumbralMagnitude
          : r.umbralMagnitude;
    const strict = r.kind === 'solar' && r.jd >= 2461041.5 && r.jd <= 2462137.5;
    assert.ok(
      Math.abs(+magnitude - nativeRef) <
        (strict ? 0.000025 : r.kind === 'solar' ? 0.000139 : 0.00032),
      r.date,
    );
    assert.equal(e.kind.toLowerCase(), r.kind);
    assert.equal(e.classification, r.type);
    assert.ok(Math.abs(e.jd - r.jd) * 86400 < 10.1, r.date);
    assert.ok(Math.abs(e.gamma - r.gamma) < 0.000095, r.date);
    const ref =
      r.kind === 'solar'
        ? r.magnitude
        : r.type === 'penumbral'
          ? r.penumbralMagnitude
          : r.umbralMagnitude;
    assert.ok(Math.abs(e.magnitude - ref) < (r.kind === 'solar' ? 0.000139 : 0.00032), r.date);
  }
});
