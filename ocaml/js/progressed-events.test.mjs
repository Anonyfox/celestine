import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import * as events from 'celestine/events';
import * as ephemeris from 'celestine/ephemeris';
import * as progressions from 'celestine/progressions';
import { toTT, toUT } from 'celestine/time';

const day = 86400;
const year = 365.25;
const rates = { Secondary: 1, Minor: 27.321582, Tertiary: 12, SolarArc: 1 };
const wrap = (x) => ((x + 540) % 360) - 180;
const jd = (birth, method, days) => birth + (days * year) / rates[method];
const window = (start, end) => ({ start, end });
const fixtures = JSON.parse(
  readFileSync(new URL('../../src/events/__fixtures__/horizons-events.json', import.meta.url)),
);

// Independent grid, then bisection in target UT, querying instantaneous placements.
// A signed-angle reversal at the antipode is not a crossing of the requested angle.
function roots(at, levels, lo, hi, stride) {
  const result = [];
  let a = lo,
    x = at(a);
  while (a < hi) {
    const b = Math.min(a + stride, hi),
      y = at(b);
    for (const angle of levels) {
      const l = wrap(x - angle),
        r = wrap(y - angle);
      if (l * r >= 0 || Math.abs(l - r) >= 180) continue;
      let left = a,
        right = b;
      for (;;) {
        const mid = left + (right - left) / 2;
        if (mid === left || mid === right) break;
        if (wrap(at(mid) - angle) < 0 === l < 0) left = mid;
        else right = mid;
      }
      result.push({ angle, targetUT: (left + right) / 2, retrograde: r < l });
    }
    a = b;
    x = y;
  }
  return result.sort((p, q) => p.targetUT - q.targetUT);
}

function adjacent(x, direction) {
  const data = new DataView(new ArrayBuffer(8));
  data.setFloat64(0, x); // The dates under test are positive.
  data.setBigUint64(0, data.getBigUint64(0) + BigInt(direction));
  return data.getFloat64(0);
}

function boundary(search, hit) {
  const t = hit.targetUT,
    before = adjacent(t, -1),
    after = adjacent(t, 1);
  assert.deepEqual(search(before, t), []);
  assert.deepEqual(search(t, after), [hit]);
  assert.deepEqual(search(after, adjacent(after, 1)), []);
  assert.deepEqual(search(t, t), []);
}

test('two births, first three secondary lunar returns against target-time bisection and chart placements', () => {
  const table = [];
  for (const birth of [2438761.125, 2451545]) {
    const natal = ephemeris.getMoonPosition(toTT(birth)).longitude;
    const search = (start, end) =>
      events.findProgressedAspectTimes(
        'Secondary',
        birth,
        { moving: 'Moon', target: { longitude: natal }, aspect: 0 },
        window(start, end),
      );
    const at = (u) =>
      progressions.getProgressedPositions('Secondary', birth, u, ['Moon'])[0].longitude;
    const a = birth + 1,
      b = birth + 86 * year;
    const reference = roots(at, [natal], a, b, year / 2);
    const hits = search(a, b);
    assert.equal(reference.length, 3);
    assert.equal(hits.length, 3);
    const chart = progressions.prepareProgression(
      birth,
      { latitude: 0, longitude: 0 },
      { bodies: ['Moon'] },
    );
    for (const [i, h] of hits.entries()) {
      const targetSeconds = Math.abs(h.targetUT - reference[i].targetUT) * day;
      assert.ok(targetSeconds < 0.02, 'target-time bisection difference ' + targetSeconds + ' s');
      const p = chart(h.targetUT).planets[0].position;
      assert.ok(Math.abs(wrap(p.longitude - p.natalLongitude)) * 3600 < 0.00006);
      assert.equal(h.retrograde, false);
      boundary(search, h);
      table.push({ birth, return: i + 1, ageYears: (h.targetUT - birth) / year, targetSeconds });
    }
  }
  assert.ok(Math.abs(table[0].ageYears - table[3].ageYears) > 0.01);
  console.log('Secondary lunar returns', JSON.stringify(table));
});

test('direct, retrograde and solar-arc sign changes match a separate numerical search', () => {
  const levels = Array.from({ length: 12 }, (_, i) => 30 * i);
  // Mercury crosses Capricorn going direct, retrograde, then direct again.
  const birth = toUT(2460275);
  for (const method of Object.keys(rates)) {
    const a = jd(birth, method, -1),
      b = jd(birth, method, 60);
    const search = (start, end) =>
      events.findProgressedSignIngresses(method, birth, 'Mercury', window(start, end));
    const at = (u) =>
      progressions.getProgressedPositions(method, birth, u, ['Mercury'])[0].longitude;
    const reference = roots(at, levels, a, b, year / rates[method] / 4);
    const hits = search(a, b);
    assert.equal(hits.length, reference.length, method);
    assert.ok(hits.length > 0, method);
    if (method === 'SolarArc') assert.ok(hits.every((x) => !x.retrograde));
    else assert.ok(hits.some((x) => x.retrograde));
    for (const [i, h] of hits.entries()) {
      const r = reference[i],
        dt = Math.abs(h.targetUT - r.targetUT) * day;
      assert.ok(dt < 0.03, method + ' ingress target error ' + dt + ' s');
      assert.equal(h.sign, (r.angle / 30 + (r.retrograde ? 11 : 0)) % 12);
      assert.equal(h.retrograde, r.retrograde);
      assert.ok(Math.abs(wrap(at(h.targetUT) - r.angle)) * 3600 < 0.00002);
      boundary(search, h);
    }
  }
});

test('progressed lunar phases match target-time elongations, including dates before birth', () => {
  const birth = 2451545,
    angles = [0, 90, 180, 270];
  for (const method of Object.keys(rates)) {
    const a = jd(birth, method, -16),
      b = jd(birth, method, 18);
    const at = (u) => progressions.getProgressedMoonPhase(method, birth, u).elongation;
    const reference = roots(at, angles, a, b, year / rates[method] / 2);
    const search = (start, end) =>
      events.findProgressedLunarPhases(method, birth, window(start, end));
    const hits = search(a, b);
    assert.equal(hits.length, reference.length);
    if (method === 'SolarArc') {
      assert.equal(hits.length, 0);
      assert.equal(at(a), at(b));
      continue;
    }
    assert.ok(hits.some((h) => h.targetUT < birth) && hits.some((h) => h.targetUT > birth));
    for (const [i, h] of hits.entries()) {
      assert.equal(h.angle, reference[i].angle);
      assert.ok(Math.abs(h.targetUT - reference[i].targetUT) * day < 0.03);
      assert.ok(Math.abs(wrap(at(h.targetUT) - h.angle)) * 3600 < 0.00006);
      boundary(search, h);
    }
  }
});

test('projected events retain the independent Horizons ingress and lunar-phase epochs', () => {
  const maxima = {};
  // Each body's worst measured mean-frame result on its 12 Horizons rows,
  // rounded up in symbolic seconds. Report actual target-time offsets too.
  const ceiling = {
    Sun: 6.81,
    Moon: 2.1,
    Mercury: 5.06,
    Venus: 18.43,
    Mars: 9.51,
    Jupiter: 181.6,
    Saturn: 173.07,
    Uranus: 1293.96,
    Neptune: 116.02,
    Pluto: 462.47,
  };
  for (const kind of ['phase', 'ingress']) {
    const rows = fixtures.filter((r) => r.kind === kind);
    assert.equal(rows.length, kind === 'phase' ? 64 : 120);
    const result = { symbolicSeconds: 0, secondaryMinutes: 0, body: null };
    for (const r of rows) {
      const epoch = kind === 'phase' ? r.jd : r.jdMean,
        ut = toUT(epoch);
      const birth = ut - 10,
        w = window(jd(birth, 'Secondary', 9.8), jd(birth, 'Secondary', 10.2));
      const hits =
        kind === 'phase'
          ? events.findProgressedLunarPhases('Secondary', birth, w)
          : events.findProgressedSignIngresses('Secondary', birth, r.body, w);
      assert.equal(hits.length, 1, kind + ' ' + r.body + ' ' + epoch);
      const [h] = hits;
      if (kind === 'phase') assert.equal(h.angle, r.angle);
      else {
        assert.equal(h.retrograde, r.retrograde);
        assert.equal(h.sign, (r.angle / 30 + (r.retrograde ? 11 : 0)) % 12);
      }
      const dt = Math.abs(h.symbolicTT - epoch) * day;
      const [ordinary] =
        kind === 'phase'
          ? events.findLunarPhases(epoch - 0.2, epoch + 0.2)
          : events.findSignIngresses(r.body, epoch - 0.2, epoch + 0.2);
      assert.ok(Math.abs(ordinary.jd - h.symbolicTT) * day < 0.0001);
      assert.ok(dt < (kind === 'phase' ? 3.061 : ceiling[r.body]), r.body + ' ' + dt + ' s');
      const minutes = (Math.abs(h.targetUT - jd(birth, 'Secondary', 10)) * day) / 60;
      if (dt > result.symbolicSeconds) {
        result.symbolicSeconds = dt;
        result.secondaryMinutes = minutes;
        result.body = r.body;
      }
    }
    maxima[kind] = result;
  }
  console.log('Horizons progression timing', JSON.stringify(maxima));
});

test('progressed queries validate intervals and expose identical CommonJS results', () => {
  const cjs = createRequire(import.meta.url)('celestine/events'),
    birth = 2451545;
  for (const [name, args] of [
    ['findProgressedLunarPhases', []],
    ['findProgressedSignIngresses', ['Moon']],
  ]) {
    const query = (api, w, method = 'Secondary') => api[name](method, birth, ...args, w);
    const w = window(birth, birth + year * 9);
    assert.deepEqual(query(cjs, w), query(events, w));
    for (const m of Object.keys(rates)) {
      assert.deepEqual(query(events, window(birth, birth), m), []);
      assert.throws(() => query(events, window(birth, birth - 1), m));
      assert.throws(() => query(events, window(birth, Infinity), m));
    }
  }
});

test('progressed window splits preserve events across fitted ephemeris and search-cadence boundaries', () => {
  for (const tt of [2378497, 2524594]) {
    const birth = toUT(tt),
      a = jd(birth, 'Secondary', -80),
      b = jd(birth, 'Secondary', 80);
    for (const body of ['Moon', 'Mercury', 'Ceres', 'Juno']) {
      const scan = (start, end) =>
        events.findProgressedSignIngresses('Secondary', birth, body, window(start, end));
      const all = scan(a, b);
      assert.ok(all.length >= 1);
      assert.deepEqual([...scan(a, birth), ...scan(birth, b)], all);
      for (const h of all) boundary(scan, h);
    }
  }
});

test('lunar phase search agrees with the general two-body search inside and outside the fitted date range', () => {
  for (const tt of [2340000, 2378497, 2451545, 2524594, 2560000]) {
    const actual = events.findLunarPhases(tt - 40, tt + 40);
    const general = events.findCrossings('Moon', [0, 90, 180, 270], tt - 40, tt + 40, {
      relativeTo: 'Sun',
    });
    assert.ok(actual.length >= 9);
    assert.deepEqual(actual, general);
  }
});

test('station pairs keep exact half-open TT ownership across search windows', () => {
  for (const body of ['Mercury', 'Saturn']) {
    const start = 2460250.125, end = start + 850;
    const find = (a,b) => events.findRetrogradePeriods(body, window(a,b));
    const [p] = find(start,end);
    const a = p.begins.jd, b = p.ends.jd, ulp = 2 ** -31;
    for (const [lo, hi, count] of [
      [a, b, 0], [a, b+ulp, 1], [a-ulp, b+ulp, 1], [a+ulp, b+ulp, 0],
    ]) {
      const pairs = find(lo,hi);
      assert.equal(pairs.length,count);
      const at = events.getRetrogradeProgress(body, (a+b)/2, window(lo,hi));
      if (count) {
        assert.deepEqual(pairs[0].begins,p.begins);
        assert.deepEqual(pairs[0].ends,p.ends);
        assert.deepEqual(at.period,pairs[0]);
      } else assert.equal(at,undefined);
    }
  }
});
