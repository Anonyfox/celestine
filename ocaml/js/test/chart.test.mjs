// Module 12 on the generated JS: celestine/chart, celestine/transits, celestine/progressions.
// Accuracy is the OCaml exam (ocaml/test/{chart,transits,progressions}); here: the bindings build
// the documented shapes, validate input, agree with main where main is right, and keep the
// production contract's fields (AGENTS.md: planets[].name, signName, degree, formatted,
// isRetrograde; angles.ascendant.signName, degree, formatted; nodes out of planets[]).
import assert from 'node:assert/strict';
import { existsSync } from 'node:fs';
import { resolve } from 'node:path';
import { test } from 'node:test';
import * as chart from '../dist/chart.js';
import * as pr from '../dist/progressions.js';
import * as tr from '../dist/transits.js';

const root = resolve(import.meta.dirname, '../../..');
const has = (p) => existsSync(resolve(root, p));
const mainChart = has('node_modules/celestine-main/dist/chart/index.js')
  ? await import(resolve(root, 'node_modules/celestine-main/dist/chart/index.js'))
  : null;
const needMain = {
  skip: mainChart ? false : 'main build missing (npm ci installs celestine-main)',
};

const birth = {
  year: 1990,
  month: 6,
  day: 15,
  hour: 14,
  minute: 30,
  second: 0,
  timezone: 2,
  latitude: 52.52,
  longitude: 13.405,
};
const wrap = (x) => (((x % 360) + 540) % 360) - 180;

test('chart: contract fields, bodies, points, angles, houses', () => {
  const c = chart.calculateChart(birth, { houseSystem: 'placidus' });
  assert.deepEqual(c.planets.map((p) => p.name).slice(0, 5), [
    'Sun',
    'Moon',
    'Mercury',
    'Venus',
    'Mars',
  ]);
  for (const p of c.planets) {
    for (const k of ['signName', 'degree', 'formatted', 'isRetrograde', 'house', 'longitudeSpeed'])
      assert.ok(k in p, k);
    assert.ok(p.house >= 1 && p.house <= 12);
    assert.equal(p.isRetrograde, p.longitudeSpeed < 0);
  }
  assert.ok(!c.planets.some((p) => /Node|Lilith/.test(p.name)), 'nodes stay out of planets[]');
  assert.deepEqual(
    c.points.map((p) => p.name),
    ['TrueNorthNode', 'TrueSouthNode', 'Lilith'],
  );
  assert.ok(Math.abs(wrap(c.points[1].longitude - c.points[0].longitude - 180)) < 1e-9);
  for (const k of ['signName', 'degree', 'formatted']) assert.ok(k in c.angles.ascendant);
  assert.ok(
    Math.abs(wrap(c.angles.descendant.longitude - c.angles.ascendant.longitude - 180)) < 1e-9,
  );
  assert.equal(c.houses.cusps.length, 12);
  assert.ok(Math.abs(wrap(c.houses.cusps[0].longitude - c.angles.ascendant.longitude)) < 1e-9);
  assert.ok(Math.abs(wrap(c.houses.cusps[9].longitude - c.angles.midheaven.longitude)) < 1e-9);
  assert.ok(Math.abs(c.houses.cusps.reduce((s, x) => s + x.size, 0) - 360) < 1e-9);
  // lots mirror each other in the ascendant
  assert.ok(
    Math.abs(wrap(c.lots[0].longitude + c.lots[1].longitude - 2 * c.angles.ascendant.longitude)) <
      1e-9,
  );
  assert.equal(c.isDaytime, c.planets[0].house >= 7);
  assert.ok(c.deltaT > 50 && c.deltaT < 65);
  assert.ok(c.aspects.length > 0 && c.aspects.every((a) => a.orb >= a.deviation));
  assert.equal(c.warnings.length, 0);
});

test('chart: agrees with main (same positions, angles, signs and houses)', needMain, () => {
  const ours = chart.calculateChart(birth);
  const main = mainChart.calculateChart(birth);
  for (let k = 0; k < 10; k++) {
    assert.equal(ours.planets[k].name, main.planets[k].name);
    assert.ok(
      Math.abs(wrap(ours.planets[k].longitude - main.planets[k].longitude)) * 3600 < 2,
      ours.planets[k].name,
    );
    assert.equal(ours.planets[k].signName, main.planets[k].signName);
    assert.equal(ours.planets[k].house, main.planets[k].house);
  }
  assert.ok(
    Math.abs(wrap(ours.angles.ascendant.longitude - main.angles.ascendant.longitude)) * 3600 < 1,
  );
  assert.equal(ours.angles.ascendant.formatted, main.angles.ascendant.formatted);
  assert.equal(ours.isDaytime, main.calculated.isDaytime);
});

test('chart: IANA zones, chartAt, options and validation', () => {
  const a = chart.calculateChart(birth);
  const b = chart.calculateChart({ ...birth, timezone: 'Europe/Berlin' });
  assert.ok(Math.abs(a.jdUT - b.jdUT) < 1e-9);
  const winter = chart.calculateChart({ ...birth, month: 1, timezone: 'Europe/Berlin' });
  const fixed = chart.calculateChart({ ...birth, month: 1, timezone: 1 });
  assert.ok(Math.abs(winter.jdUT - fixed.jdUT) < 1e-9);
  // 02:30 on the spring-forward night does not exist in Berlin
  assert.throws(
    () => chart.calculateChart({ ...birth, month: 3, day: 25, hour: 2, timezone: 'Europe/Berlin' }),
    RangeError,
  );
  const at = chart.calculateChartAt(a.jd, birth);
  assert.ok(Math.abs(at.planets[1].longitude - a.planets[1].longitude) < 1e-9);
  const t = chart.calculateChart(birth, {
    includeNutation: true,
    houseSystem: 'koch',
    bodies: ['Sun', 'Moon'],
    points: [],
    aspects: false,
  });
  assert.equal(t.frame, 'true');
  assert.equal(t.houses.system, 'koch');
  assert.equal(t.planets.length, 2);
  assert.equal(t.aspects.length, 0);
  const polar = chart.calculateChart({ ...birth, latitude: 70 });
  assert.equal(polar.houses.system, 'porphyry');
  assert.equal(polar.warnings.length, 1);
  const old = chart.calculateChart({ ...birth, year: 1550 });
  assert.ok(!old.planets.some((p) => p.name === 'Chiron'));
  assert.ok(old.warnings.length >= 5);
  assert.throws(() => chart.calculateChart({ ...birth, latitude: 90 }), RangeError);
  assert.throws(() => chart.calculateChart({ ...birth, month: 2, day: 30 }), RangeError);
  assert.throws(() => chart.calculateChart({ ...birth, timezone: 'Mars/Olympus' }), RangeError);
  assert.throws(() => chart.calculateChart(birth, { houseSystem: 'nope' }), RangeError);
  assert.throws(() => chart.calculateChart(birth, { bodies: ['TrueNorthNode'] }), RangeError);
});

test('transits: snapshot, search, ingresses, retrograde, next hit', () => {
  const c = chart.calculateChart(birth);
  const pts = tr.chartToNatalPoints(c);
  assert.ok(pts.some((p) => p.name === 'Ascendant' && p.kind === 'angle'));
  const jd = 2461000.5;
  const now = tr.getTransits(pts, jd);
  for (const x of now) {
    assert.ok(x.deviation <= x.orb);
    assert.ok(x.phase === 'applying' || x.phase === 'separating');
  }
  assert.equal(tr.transitOrb('Sun', { name: 'Moon' }, 'conjunction'), 5);
  assert.equal(tr.transitOrb('Saturn', { name: 'Ascendant' }, 'square'), 3.5);
  const s = tr.searchTransits(pts, jd, jd + 120, { bodies: ['Sun', 'Mars', 'Saturn'] });
  for (const p of s) {
    assert.ok(p.enterJD <= p.exact[0].jd && p.exact.at(-1).jd <= p.leaveJD);
    assert.equal(p.clipped.start, p.enterJD === jd);
  }
  for (let k = 1; k < s.length; k++) assert.ok(s[k - 1].exact[0].jd <= s[k].exact[0].jd);
  const ing = tr.findHouseIngresses('Sun', c, jd, jd + 365);
  assert.ok(ing.length >= 11 && ing.length <= 14);
  const rp = tr.findRetrogradePeriods('Mercury', jd, jd + 365);
  assert.ok(rp.length >= 3);
  for (const p of rp)
    assert.ok(p.shadow.start.jd < p.stationRetrograde.jd && p.stationDirect.jd < p.shadow.end.jd);
  const prog = tr.getRetrogradeProgress(
    'Mercury',
    (rp[1].stationRetrograde.jd + rp[1].stationDirect.jd) / 2,
  );
  assert.equal(prog.phase, 'retrograde');
  assert.ok(Math.abs(prog.progress - 0.5) < 1e-6);
  const next = tr.findNextTransit('Saturn', 100, 90, jd);
  assert.ok(next.jd > jd);
  assert.throws(() => tr.findRetrogradePeriods('Sun', jd, jd + 10), RangeError);
  assert.throws(() => tr.searchTransits(pts, jd, jd + 10, { aspects: ['bogus'] }), RangeError);
});

test('progressions: secondary state, angles, events', () => {
  const c = chart.calculateChart({
    year: 1879,
    month: 3,
    day: 14,
    hour: 11,
    minute: 30,
    timezone: 0.667,
    latitude: 48.4,
    longitude: 10.0,
  });
  const jd = c.jd + 42.74 * pr.TROPICAL_YEAR;
  const p = pr.calculateProgression(c, jd);
  assert.ok(Math.abs(p.age - 42.74) < 1e-9);
  assert.ok(Math.abs(p.progressedJD - (c.jd + 42.74)) < 1e-9);
  const sun = p.planets.find((x) => x.name === 'Sun');
  assert.ok(Math.abs(sun.arc - p.solarArc) < 1e-9);
  const moon = p.planets.find((x) => x.name === 'Moon');
  assert.ok(moon.arc > 500 && moon.arc < 600, `${moon.arc}`);
  assert.ok(
    Math.abs(wrap(p.angles.ascendant.longitude - c.angles.ascendant.longitude - p.solarArc)) < 1e-9,
  );
  const ra = pr.calculateProgression(c, jd, { angleMethod: 'naibod' });
  // Naibod: RAMC advances by the Sun's mean motion per progressed day; MC = atan2(sin α, cos α cos ε)
  const d2r = Math.PI / 180,
    alpha = (c.siderealTime + (360 / pr.TROPICAL_YEAR) * (p.progressedJD - c.jd)) * d2r;
  const mc = Math.atan2(Math.sin(alpha), Math.cos(alpha) * Math.cos(c.obliquity * d2r)) / d2r;
  assert.ok(Math.abs(wrap(ra.angles.midheaven.longitude - mc)) < 1e-9);
  const sa = pr.calculateProgression(c, jd, { type: 'solar-arc' });
  assert.ok(
    sa.planets.every(
      (x, k) => Math.abs(wrap(x.longitude - c.planets[k].longitude - p.solarArc)) < 1e-9,
    ),
  );
  const ev = pr.findProgressionEvents(c, c.jd, c.jd + 40 * pr.TROPICAL_YEAR);
  for (let k = 1; k < ev.length; k++) assert.ok(ev[k - 1].jd <= ev[k].jd);
  assert.ok(
    ev.some((e) => e.kind === 'lunation') &&
      ev.some((e) => e.kind === 'ingress' && e.body === 'Moon'),
  );
  assert.ok(
    !ev.some((e) => e.kind === 'aspect' && e.body === e.point && Math.abs(e.jd - c.jd) < 1e-5),
    'no birth self-hits',
  );
  const dir = pr.findProgressionEvents(c, c.jd, c.jd + 40 * pr.TROPICAL_YEAR, {
    type: 'solar-arc',
  });
  assert.ok(dir.length > 0 && dir.every((e) => e.kind === 'aspect' || e.kind === 'ingress'));
  assert.throws(() => pr.calculateProgression(c, jd, { type: 'quaternary' }), RangeError);
  assert.throws(() => pr.calculateProgression({}, jd), TypeError);
});
