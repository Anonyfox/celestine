import assert from 'node:assert/strict';
import test from 'node:test';
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { observeBody } from 'celestine/ephemeris';
import { findAltitudeCrossings, findMeridianPassages } from 'celestine/events';
import { toUT } from 'celestine/time';

const { cases } = JSON.parse(
  readFileSync(new URL('../test/horizon/de440-events.json', import.meta.url)),
);
const reader = fileURLToPath(
  new URL('../../_build/default/ocaml/test/ephemeris_reader.exe', import.meta.url),
);
const signed = (degrees) => ((degrees + 540) % 360) - 180;
const secondsPerDay = 86400;

function search(c, start = c.startTT, end = c.endTT) {
  return c.type === 'altitude'
    ? findAltitudeCrossings(c.body, c.observer, start, end, c.horizon)
    : { events: findMeridianPassages(c.body, c.observer, start, end) };
}

function residual(c, tt, kind) {
  const horizontal = observeBody(c.body, tt, c.observer);
  if (c.type === 'meridian') return signed(horizontal.hourAngle - (kind === 'upper' ? 0 : 180));
  if (typeof c.horizon === 'number') return horizontal.altitude - c.horizon;
  const twilight = { civil: -6, nautical: -12, astronomical: -18 };
  if (Object.hasOwn(twilight, c.horizon)) return horizontal.altitude - twilight[c.horizon];
  const radiusKm = c.horizon === 'sunrise' ? 695700 : 1737.4;
  const angularRadius = (180 / Math.PI) * Math.asin(radiusKm / (149597870.7 * horizontal.distance));
  return horizontal.altitude + 34 / 60 + angularRadius;
}

function readNative(rows = cases) {
  const input = rows.map(({ type, body, observer: o, startTT, endTT, horizon }) =>
    [
      'horizon',
      type,
      body,
      o.latitude,
      o.longitude,
      o.elevation ?? 0,
      startTT,
      endTT,
      horizon ?? '-',
    ].join(' '),
  );
  const output = execFileSync(reader, { input: input.join('\n') + '\n', encoding: 'utf8' })
    .trim()
    .split('\n');
  assert.equal(output.length, rows.length);
  return output.map((line) => {
    const [altitude, hourAngle, initial, ...words] = line.split(' ');
    const events = [];
    for (let i = 0; i < words.length; i += 3)
      events.push({ kind: words[i], jd: Number(words[i + 1]), jdUT: Number(words[i + 2]) });
    return { altitude: Number(altitude), hourAngle: Number(hourAngle), initial, events };
  });
}

test('DE440 topocentric horizon events and signed hour angles agree on native OCaml and JS', () => {
  const native = readNative();
  for (const [i, c] of cases.entries()) {
    const n = native[i],
      horizontal = observeBody(c.body, c.startTT, c.observer);
    const lunarShoulder = c.id === 'arctic-lunar-shoulder';
    for (const actual of [horizontal, n]) {
      assert.ok(
        Math.abs(actual.altitude - c.startAltitude) * 3600 < 0.6,
        c.id + ' starting altitude',
      );
      assert.ok(actual.hourAngle >= -180 && actual.hourAngle <= 180, c.id + ' signed hour angle');
      assert.ok(
        Math.abs(signed(actual.hourAngle - c.startHourAngle)) * 3600 < (lunarShoulder ? 1.1 : 0.8),
        c.id + ' starting hour angle',
      );
    }
    const result = search(c);
    if (c.type === 'altitude') {
      assert.equal(result.initial, c.initial, c.id);
      assert.equal(n.initial, c.initial, c.id);
    }
    for (const events of [result.events, n.events]) {
      assert.deepEqual(
        events.map((e) => e.kind),
        c.events.map((e) => e.kind),
        c.id,
      );
      for (const [j, e] of events.entries()) {
        const ref = c.events[j];
        // At the pole the Sun gains only ~0.0165 arcseconds of altitude per
        // second at the equinox. A 0.024″ position difference shifts the
        // apparent crossing time by about 1.4 seconds.
        const slow = lunarShoulder
          ? 29
          : c.id === 'north-pole-seasonal-rise'
            ? 1.8
            : c.id === 'arctic-grazing-pair'
              ? 0.55
              : undefined;
        if (lunarShoulder) {
          const altitudeError = Math.abs(residual(c, ref.jd)) * 3600;
          assert.ok(altitudeError < 0.030, c.id + ' altitude error ' + altitudeError + ' arcsec');
        }
        const ttError = Math.abs(e.jd - ref.jd) * secondsPerDay;
        const utError = Math.abs(e.jdUT - ref.jdUT) * secondsPerDay;
        assert.ok(ttError <= (slow ?? 0.045), c.id + ' TT error ' + ttError + ' s');
        assert.ok(utError <= (slow ?? 0.07), c.id + ' UT1 error ' + utError + ' s');
        assert.ok(Math.abs(e.jdUT - toUT(e.jd)) < 1e-9, c.id + ' UT conversion');
        assert.ok(Math.abs(residual(c, e.jd, e.kind)) < 4e-7, c.id + ' root residual');
        assert.ok(Math.abs(e.jd - result.events[j].jd) <= 1e-9, c.id + ' native/JS root agreement');
      }
    }
  }
});

test('each horizon event has one owner when a window is split at the event itself', () => {
  for (const c of cases) {
    const whole = search(c).events;
    for (const [i, e] of whole.entries()) {
      const left = search(c, c.startTT, e.jd),
        right = search(c, e.jd, c.endTT);
      assert.deepEqual(left.events, whole.slice(0, i), c.id + ' left boundary');
      assert.deepEqual(right.events, whole.slice(i), c.id + ' right boundary');
      const point = search(c, e.jd, e.jd);
      assert.deepEqual(point.events, [], c.id + ' empty interval');
      if (c.type === 'altitude') {
        assert.equal(right.initial, 'on', c.id + ' exact boundary');
        assert.equal(point.initial, 'on', c.id + ' point query');
      }
    }
  }
});

// Ternary search on the public point observation independently of the event
// solver. The fitted altitude value is specific to this floating-point backend.
function extremeAltitude(c, lo, hi, direction) {
  const value = (jd) => direction * observeBody(c.body, jd, c.observer).altitude;
  while ((hi - lo) * secondsPerDay > 0.0003) {
    const a = lo + (hi - lo) / 3,
      b = hi - (hi - lo) / 3;
    if (value(a) < value(b)) hi = b;
    else lo = a;
  }
  return direction * Math.min(value(lo), value(hi), value((lo + hi) / 2));
}

test('a topocentric grazing minimum separates a touch, two close crossings, and a miss', () => {
  const c = cases.find((row) => row.id === 'arctic-grazing-pair');
  const minimum = extremeAltitude(c, c.events[0].jd, c.events[1].jd, 1);
  const query = (horizon) => search({ ...c, horizon }).events;
  assert.deepEqual(
    query(minimum).map((e) => e.kind),
    ['touch'],
  );
  const close = query(minimum + 1e-7);
  assert.deepEqual(
    close.map((e) => e.kind),
    ['set', 'rise'],
  );
  assert.ok((close[1].jd - close[0].jd) * secondsPerDay < 4);
  assert.deepEqual(query(minimum - 1e-7), []);
});

test('a changing declination can give three crossings on one apparently monotone limb', () => {
  // At this latitude the Sun's daily rotational motion and its seasonal
  // northward drift almost cancel. The two stationary points lie between
  // consecutive 22.5-minute grid samples.
  const solar = {
    type: 'altitude',
    body: 'Sun',
    observer: { latitude: 89.93712455588754, longitude: -0.6464990367091019 },
    startTT: 2451623.237,
    endTT: 2451623.279,
  };
  // Centre the synthetic threshold between the two extrema of the actual
  // position model. The fixed geographic site and time brackets still require
  // the solver to resolve the same sub-grid reversal.
  const peak = extremeAltitude(solar, 2451623.254, 2451623.258, -1);
  const trough = extremeAltitude(solar, 2451623.258, 2451623.262, 1);
  assert.ok(peak > trough && peak - trough < 1e-7);
  solar.horizon = (peak + trough) / 2;
  const lunar = cases.find((c) => c.id === 'arctic-lunar-shoulder');
  for (const c of [solar, lunar]) {
    const expected = [];
    let left = c.startTT,
      fl = residual(c, left);
    for (let right = left + 10 / secondsPerDay; right <= c.endTT; right += 10 / secondsPerDay) {
      const fr = residual(c, right);
      if (fl * fr < 0) {
        let a = left,
          b = right;
        for (let i = 0; i < 24; i++) {
          const mid = a + (b - a) / 2;
          if (residual(c, mid) * fl > 0) a = mid;
          else b = mid;
        }
        expected.push({ jd: a + (b - a) / 2, kind: fr > 0 ? 'rise' : 'set' });
      }
      left = right;
      fl = fr;
    }
    const events = search(c).events;
    assert.deepEqual(
      expected.map((e) => e.kind),
      ['rise', 'set', 'rise'],
    );
    assert.deepEqual(
      events.map((e) => e.kind),
      expected.map((e) => e.kind),
      c.body,
    );
    for (let i = 0; i < events.length; i++) {
      // The solar shoulder changes by only ~6e-10 degree/second: interpolation
      // and the independent bracket can round to adjacent representable roots.
      assert.ok(Math.abs(events[i].jd - expected[i].jd) * secondsPerDay < 0.002, c.body);
    }
  }
});

test('at the geographic pole the Sun touches its seasonal maximum between two days', () => {
  const pole = cases.find((c) => c.id === 'north-pole-meridian');
  const c = { ...pole, type: 'altitude', startTT: pole.startTT - 1, endTT: pole.endTT + 2 };
  const maximum = extremeAltitude(c, c.startTT, c.endTT, -1);
  const query = (horizon) => search({ ...c, horizon }).events.map((e) => e.kind);
  assert.deepEqual(query(maximum), ['touch']);
  assert.deepEqual(query(maximum - 1e-7), ['rise', 'set']);
  assert.deepEqual(query(maximum + 1e-7), []);
});

test('a Neptune meridian passage at the far edge of a quarter-day cell is retained', () => {
  const observer = { latitude: 72.2870353, longitude: 96.7986137, elevation: 0 };
  const crossings = findMeridianPassages(
    'Neptune',
    observer,
    2456802.3562665367,
    2456803.854624255,
  );
  const passage = crossings.find((e) => e.kind === 'lower' && Math.abs(e.jd - 2456803) < 0.001);
  assert.ok(passage);
  assert.ok(Math.abs(signed(observeBody('Neptune', passage.jd, observer).hourAngle - 180)) < 4e-7);
});

test('horizon conventions accept physical bodies and validate even an empty interval', () => {
  const { observer, startTT: start, endTT: end } = cases[0];
  const altitude = (body, horizon, site = observer) =>
    findAltitudeCrossings(body, site, start, start, horizon);
  assert.deepEqual(
    findAltitudeCrossings('Sun', observer, start, end),
    findAltitudeCrossings('Sun', observer, start, end, 0),
  );
  for (const body of [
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
  ]) {
    assert.equal(altitude(body, -90).initial, 'above');
    assert.equal(altitude(body, 90).initial, 'below');
    assert.deepEqual(findMeridianPassages(body, observer, start, start), []);
  }
  for (const body of [
    'NorthNode',
    'SouthNode',
    'TrueNorthNode',
    'TrueSouthNode',
    'Lilith',
    'TrueLilith',
  ]) {
    assert.throws(() => altitude(body, 0));
    assert.throws(() => findMeridianPassages(body, observer, start, start));
  }
  for (const h of [91, -91, Infinity, NaN, 'moonrise', 'unknown'])
    assert.throws(() => altitude('Sun', h));
  for (const h of ['sunrise', 'civil', 'nautical', 'astronomical'])
    assert.throws(() => altitude('Moon', h));
  assert.throws(() => altitude('Sun', 0, { latitude: 91, longitude: 0 }));
  assert.throws(() => findMeridianPassages('Sun', observer, end, start));
  assert.throws(() => findAltitudeCrossings('Sun', observer, NaN, end));
});

test('horizon crossings at the former small-body join retain half-open ownership', () => {
  const endOfFit = 2524594,
    ulp = 2 ** -31;
  const observer = { latitude: 45, longitude: 10 };
  for (const body of ['Chiron', 'Ceres', 'Pallas', 'Juno', 'Vesta']) {
    const level = observeBody(body, endOfFit, observer).altitude;
    const before = observeBody(body, endOfFit - ulp, observer).altitude;
    const after = observeBody(body, endOfFit + ulp, observer).altitude;
    const kind = before < level ? 'rise' : 'set';
    assert.ok(kind === 'rise' ? before < level && level < after : before > level && level > after);
    const at = (a, b, h = level) => findAltitudeCrossings(body, observer, a, b, h);
    const left = endOfFit - 1e-4,
      right = endOfFit + 1e-4;
    assert.deepEqual(at(left, endOfFit).events, []);
    const hit = at(endOfFit, right);
    assert.equal(hit.initial, 'on');
    assert.deepEqual(hit.events, [{ kind, jd: endOfFit, jdUT: toUT(endOfFit) }]);
    assert.deepEqual(at(left, right).events, hit.events);
    const nativeCase = { type: 'altitude', body, observer, horizon: 0 };
    const [{ altitude: nativeLevel }] = readNative([
      { ...nativeCase, startTT: endOfFit, endTT: endOfFit },
    ]);
    const [native] = readNative([
      { ...nativeCase, startTT: left, endTT: right, horizon: nativeLevel },
    ]);
    assert.deepEqual(native.events, hit.events);
    const next = at(left, right, (level + observeBody(body, right, observer).altitude) / 2);
    assert.equal(next.events.length, 1);
    assert.equal(next.events[0].kind, kind);
    assert.ok(next.events[0].jd > endOfFit && next.events[0].jd < right);
  }
});

test('lunar directions match DE440 over four centuries with shared UT1', async () => {
  const { observerAtInstant } = await import('celestine/ephemeris');
  const { sites, rows } = JSON.parse(
    readFileSync(new URL('../test/horizon/de440-lunar-directions.json', import.meta.url)),
  );
  const radians = Math.PI / 180;
  function separation(lon, lat, refLon, refLat) {
    // Haversine separation in arcseconds remains well conditioned for small errors.
    const chord = Math.sin((lat - refLat) * radians / 2) ** 2
      + Math.cos(lat * radians) * Math.cos(refLat * radians)
      * Math.sin((lon - refLon) * radians / 2) ** 2;
    return 7200 * Math.asin(Math.sqrt(chord)) / radians;
  }
  assert.equal(rows.length, 24);
  let equatorialSquares = 0, horizontalSquares = 0;
  for (const [tt, ut, site, ra, dec, azimuth, altitude] of rows) {
    const instant = { tt, ut, deltaTSeconds: (tt - ut) * 86400 };
    const position = observerAtInstant(instant, sites[site])('Moon');
    const { x, y, z } = position.vector;
    const equatorial = separation(Math.atan2(y, x) / radians,
      Math.atan2(z, Math.hypot(x, y)) / radians, ra, dec);
    const horizontal = separation(position.azimuth, position.altitude, azimuth, altitude);
    const label = sites[site].name + ' at TT ' + tt;
    assert.ok(equatorial <= 1.10, label + ' equatorial error ' + equatorial + ' arcseconds');
    assert.ok(horizontal <= 1.58, label + ' horizontal error ' + horizontal + ' arcseconds');
    equatorialSquares += equatorial ** 2;
    horizontalSquares += horizontal ** 2;
  }
  assert.ok(Math.sqrt(equatorialSquares / rows.length) <= 0.33, 'equatorial RMS arcseconds');
  assert.ok(Math.sqrt(horizontalSquares / rows.length) <= 0.52, 'horizontal RMS arcseconds');
});
