// Module 11 phase A on the generated JS: the public surface of celestine/events and its agreement
// with main's build. Accuracy against USNO and JPL Horizons is the OCaml exam (ocaml/test/events);
// here: the binding maps the engine's events correctly, validates input, and matches main's event
// lists one-to-one within main's own precision.
import assert from 'node:assert/strict';
import { existsSync } from 'node:fs';
import { resolve } from 'node:path';
import { test } from 'node:test';
import * as ev from '../dist/events.js';

const root = resolve(import.meta.dirname, '../../..');
const main = existsSync(resolve(root, 'dist/events/index.js')) ? await import(resolve(root, 'dist/events/index.js')) : null;
const needMain = { skip: main ? false : 'main build missing (npm run build)' };

const T0 = 2460676.5; // 2025-01-01 TT
const YEAR = 365.25;
const minutes = (a, b) => Math.abs(a - b) * 1440;

test('stations: alternate, lie at speed zero, match main', needMain, () => {
  const ours = ev.findStations('Mercury', T0, T0 + 2 * YEAR);
  const theirs = main.findStations('Mercury', T0, T0 + 2 * YEAR);
  assert.equal(ours.length, theirs.length);
  ours.forEach((s, k) => {
    if (k > 0) assert.notEqual(s.type, ours[k - 1].type);
    assert.equal(s.type, theirs[k].type);
    assert.ok(minutes(s.jd, theirs[k].jd) < 30, `${s.jd} vs ${theirs[k].jd}`);
    assert.ok(s.jdUT < s.jd && s.jd - s.jdUT < 0.002);
    assert.equal(s.sign, Math.floor(s.longitude / 30));
  });
  assert.throws(() => ev.findStations('Moon', T0, T0 + 10), RangeError);
  assert.throws(() => ev.findStations('TrueNorthNode', T0, T0 + 10), RangeError);
});

test('ingresses: forward and retrograde, signs chain, match main', needMain, () => {
  for (const body of ['Mars', 'Moon', 'Venus']) {
    const ours = ev.findSignIngresses(body, T0, T0 + YEAR);
    const theirs = main.findSignIngresses(body, T0, T0 + YEAR);
    assert.equal(ours.length, theirs.length, body);
    ours.forEach((x, k) => {
      assert.equal(x.sign, (x.previousSign + (x.retrograde ? 11 : 1)) % 12);
      if (k > 0) assert.equal(x.previousSign, ours[k - 1].sign);
      assert.ok(minutes(x.jd, theirs[k].jd) < 5, `${body} ${x.jd} vs ${theirs[k].jd}`);
    });
  }
});

test('lunar phases: cycle in order, subsets, match main', needMain, () => {
  const ours = ev.findLunarPhases(T0, T0 + YEAR);
  const theirs = main.findLunarPhases(T0, T0 + YEAR);
  assert.equal(ours.length, theirs.length);
  const order = ['new-moon', 'first-quarter', 'full-moon', 'last-quarter'];
  ours.forEach((p, k) => {
    if (k > 0) assert.equal(order.indexOf(p.phase), (order.indexOf(ours[k - 1].phase) + 1) % 4);
    assert.ok(minutes(p.jd, theirs[k].jd) < 1);
    const d = (((p.moonLongitude - p.sunLongitude) % 360) + 360) % 360;
    assert.ok(Math.min(Math.abs(d - 90 * order.indexOf(p.phase)), 360 - d) < 1e-4);
  });
  const full = ev.findLunarPhases(T0, T0 + YEAR, { phases: ['full-moon'] });
  const all = ours.filter((p) => p.phase === 'full-moon');
  assert.equal(full.length, all.length);
  full.forEach((p, k) => assert.ok(minutes(p.jd, all[k].jd) < 1e-3));
  assert.throws(() => ev.findLunarPhases(T0, T0 + 30, { phases: ['blue-moon'] }), RangeError);
});

test('getMoonPhase: consistent with the phase search, observer variant', () => {
  const [full] = ev.findLunarPhases(T0, T0 + 30, { phases: ['full-moon'] });
  const m = ev.getMoonPhase(full.jd);
  assert.ok(Math.abs(m.elongation - 180) < 1e-4);
  assert.equal(m.phase, 'full-moon');
  assert.equal(m.phaseName, 'full-moon');
  assert.ok(m.illumination > 0.98);
  const q = ev.getMoonPhase(full.jd - 3.7);
  assert.equal(q.waxing, true);
  assert.equal(q.phaseName, 'waxing-gibbous');
  const topo = ev.getMoonPhase(full.jd, { latitude: 52.5, longitude: 13.4 });
  assert.ok(Math.abs(topo.illumination - m.illumination) < 0.01);
  assert.ok(Math.abs(topo.elongation - m.elongation) < 1.5); // parallax in longitude ≤ ~1°
});

test('seasons: four per year in order, match main', needMain, () => {
  const ours = ev.findSeasons(T0, T0 + 3 * YEAR);
  const theirs = main.findSeasons(T0, T0 + 3 * YEAR);
  assert.equal(ours.length, 12);
  ours.forEach((s, k) => {
    assert.equal(s.type, theirs[k].type);
    assert.ok(minutes(s.jd, theirs[k].jd) < 1);
  });
});

test('aspect times: bodies and fixed longitudes, match main', needMain, () => {
  const ours = ev.findAspectTimes('Sun', 'Mars', T0, T0 + YEAR);
  const theirs = main.findAspectTimes('Sun', 'Mars', T0, T0 + YEAR);
  assert.equal(ours.length, theirs.length);
  ours.forEach((a, k) => {
    assert.equal(a.angle, theirs[k].angle);
    if (a.angle !== 0 && a.angle !== 180) assert.equal(a.increasing, theirs[k].increasing);
    if (a.angle === 0) assert.equal(a.increasing, true);
    assert.ok(minutes(a.jd, theirs[k].jd) < 5);
  });
  const fixed = ev.findAspectTimes('Moon', 100, T0, T0 + 60, { angles: [0, 90] });
  assert.ok(fixed.length >= 6);
  for (const a of fixed) assert.equal(a.target, 100);
  assert.throws(() => ev.findAspectTimes('Sun', 'Mars', T0, T0 + 10, { angles: [200] }), RangeError);
});

test('void of course: periods tile sign stays, match main', needMain, () => {
  const ours = ev.findVoidOfCourseMoon(T0, T0 + 60);
  const theirs = main.findVoidOfCourseMoon(T0, T0 + 60);
  assert.equal(ours.length, theirs.length);
  ours.forEach((v, k) => {
    assert.ok(v.start <= v.end);
    assert.equal(v.nextSign, (v.sign + 1) % 12);
    if (v.lastAspect) assert.equal(v.lastAspect.jd, v.start);
    assert.ok(minutes(v.end, theirs[k].end) < 5);
    assert.ok(minutes(v.start, theirs[k].start) < 5, `${v.start} vs ${theirs[k].start}`);
  });
});

test('input validation', () => {
  assert.throws(() => ev.findSignIngresses('Vulcan', T0, T0 + 1), RangeError);
  assert.throws(() => ev.findSignIngresses('Mars', T0 + 1, T0), RangeError);
  assert.throws(() => ev.findSeasons(Number.NaN, T0), TypeError);
  assert.throws(() => ev.findSignIngresses('Ceres', 2700000, 2700010), RangeError); // 2680 CE: outside 1600–2500
});
