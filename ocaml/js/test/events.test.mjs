// Module 11 phase A on the generated JS: the public surface of celestine/events. Accuracy against
// USNO and JPL Horizons is the OCaml exam (ocaml/test/events); here: the binding maps the engine's
// events correctly and validates input.
import assert from 'node:assert/strict';
import { resolve } from 'node:path';
import { test } from 'node:test';
import * as ev from '../dist/events.js';

const T0 = 2460676.5; // 2025-01-01 TT
const YEAR = 365.25;
const minutes = (a, b) => Math.abs(a - b) * 1440;

test('stations: alternate, lie at speed zero', () => {
  const ours = ev.findStations('Mercury', T0, T0 + 2 * YEAR);
  ours.forEach((s, k) => {
    if (k > 0) assert.notEqual(s.type, ours[k - 1].type);
    assert.ok(s.jdUT < s.jd && s.jd - s.jdUT < 0.002);
    assert.equal(s.sign, Math.floor(s.longitude / 30));
  });
  assert.throws(() => ev.findStations('Moon', T0, T0 + 10), RangeError);
  assert.throws(() => ev.findStations('TrueNorthNode', T0, T0 + 10), RangeError);
});

test('ingresses: forward and retrograde, signs chain', () => {
  for (const body of ['Mars', 'Moon', 'Venus']) {
    const ours = ev.findSignIngresses(body, T0, T0 + YEAR);
    ours.forEach((x, k) => {
      assert.equal(x.sign, (x.previousSign + (x.retrograde ? 11 : 1)) % 12);
      if (k > 0) assert.equal(x.previousSign, ours[k - 1].sign);
    });
  }
});

test('lunar phases: cycle in order, subsets', () => {
  const ours = ev.findLunarPhases(T0, T0 + YEAR);
  const order = ['new-moon', 'first-quarter', 'full-moon', 'last-quarter'];
  ours.forEach((p, k) => {
    if (k > 0) assert.equal(order.indexOf(p.phase), (order.indexOf(ours[k - 1].phase) + 1) % 4);
    const d = (((p.moonLongitude - p.sunLongitude) % 360) + 360) % 360;
    assert.ok(Math.min(Math.abs(d - 90 * order.indexOf(p.phase)), 360 - d) < 1e-4);
  });
  const full = ev.findLunarPhases(T0, T0 + YEAR, { phases: ['full-moon'] });
  const all = ours.filter((p) => p.phase === 'full-moon');
  assert.equal(full.length, all.length);
  for (const [k, p] of full.entries()) assert.ok(minutes(p.jd, all[k].jd) < 1e-3);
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

test('seasons: four per year', () => {
  const ours = ev.findSeasons(T0, T0 + 3 * YEAR);
  assert.equal(ours.length, 12);
});

test('aspect times: bodies and fixed longitudes', () => {
  const ours = ev.findAspectTimes('Sun', 'Mars', T0, T0 + YEAR);
  for (const a of ours) if (a.angle === 0) assert.equal(a.increasing, true);
  const fixed = ev.findAspectTimes('Moon', 100, T0, T0 + 60, { angles: [0, 90] });
  assert.ok(fixed.length >= 6);
  for (const a of fixed) assert.equal(a.target, 100);
  assert.throws(
    () => ev.findAspectTimes('Sun', 'Mars', T0, T0 + 10, { angles: [200] }),
    RangeError,
  );
});

test('void of course: periods tile sign stays', () => {
  const ours = ev.findVoidOfCourseMoon(T0, T0 + 60);
  for (const v of ours) {
    assert.ok(v.start <= v.end);
    assert.equal(v.nextSign, (v.sign + 1) % 12);
    if (v.lastAspect) assert.equal(v.lastAspect.jd, v.start);
  }
});

test('input validation', () => {
  assert.throws(() => ev.findSignIngresses('Vulcan', T0, T0 + 1), RangeError);
  assert.throws(() => ev.findSignIngresses('Mars', T0 + 1, T0), RangeError);
  assert.throws(() => ev.findSeasons(Number.NaN, T0), TypeError);
  assert.throws(() => ev.findSignIngresses('Ceres', 2700000, 2700010), RangeError); // 2680 CE: outside 1800–2200
});

test('rise, set, twilight, culminations: alternate, consistent with altitude, polar behaviour', () => {
  const greenwich = { latitude: 51.4769, longitude: 0, elevation: 46 };
  const rs = ev.findRiseSet('Sun', T0, T0 + 10, greenwich);
  assert.equal(rs.length, 20);
  rs.forEach((x, k) => {
    if (k > 0) assert.notEqual(x.type, rs[k - 1].type);
    assert.ok(
      x.azimuth > (x.type === 'rise' ? 90 : 180) && x.azimuth < (x.type === 'rise' ? 180 : 270),
    );
  });
  const civil = ev.findRiseSet('Sun', T0, T0 + 10, greenwich, { horizon: 'civil' });
  assert.equal(civil.length, 20);
  assert.ok(civil[0].jd < rs[0].jd && civil[0].type === 'rise'); // dawn precedes sunrise
  const at = ev.findRiseSet('Moon', T0, T0 + 30, greenwich, { horizon: 10 });
  assert.ok(at.length > 40);
  const cu = ev.findCulminations('Mars', T0, T0 + 5, greenwich);
  assert.equal(cu.length, 10);
  for (const c of cu) {
    if (c.type === 'upper') assert.ok(Math.abs(c.azimuth - 180) < 1e-3 || c.altitude > 89);
  }
  // midnight sun: no Sun events near the June solstice at 78° N
  const [june] = ev.findSeasons(T0, T0 + 365).filter((s) => s.type === 'june-solstice');
  assert.equal(
    ev.findRiseSet('Sun', june.jd - 5, june.jd + 5, { latitude: 78, longitude: 15 }).length,
    0,
  );
  assert.throws(() => ev.findRiseSet('NorthNode', T0, T0 + 1, greenwich), RangeError);
  assert.throws(
    () => ev.findRiseSet('Sun', T0, T0 + 1, { latitude: 91, longitude: 0 }),
    RangeError,
  );
  assert.throws(
    () => ev.findRiseSet('Sun', T0, T0 + 1, greenwich, { horizon: 'golden' }),
    RangeError,
  );
});

test('eclipses: 2019–2030, next/previous, local circumstances', () => {
  const ours = ev.findEclipses(2458600, 2463100);
  const next = ev.findNextEclipse(ours[3].jd);
  assert.equal(next.jd, ours[4].jd);
  assert.equal(ev.findPreviousEclipse(ours[4].jd).jd, ours[3].jd);
  assert.equal(ev.findNextEclipse(ours[3].jd, { kinds: ['lunar'] }).kind, 'lunar');
  const aug = ours.find((e) => e.kind === 'solar' && Math.abs(e.jd - 2461265.24) < 0.1);
  const leon = ev.getSolarEclipseLocal(aug, { latitude: 42.5987, longitude: -5.5671 });
  assert.equal(leon.localType, 'total');
  assert.ok(leon.partialBegin.jd < leon.centralBegin.jd && leon.centralEnd.jd < leon.partialEnd.jd);
  assert.ok(leon.duration > 60 && leon.duration < 120);
  const sydney = ev.getSolarEclipseLocal(aug.jd, { latitude: -33.87, longitude: 151.21 });
  assert.equal(sydney.localType, 'none');
  assert.equal(sydney.partialBegin, null);
  const mar = ours.find((e) => e.kind === 'lunar' && e.type === 'total');
  const hon = ev.getLunarEclipseLocal(mar, { latitude: 21.3, longitude: -157.86 });
  assert.ok(hon.visibleDuringUmbral && hon.durations.total > 0);
  assert.throws(() => ev.getSolarEclipseLocal(mar, { latitude: 0, longitude: 0 }), RangeError);
});

test('local days (IANA fixture), ascendant signs, signs during, transit passes', async () => {
  const { readFileSync } = await import('node:fs');
  const iana = JSON.parse(
    readFileSync(
      resolve(import.meta.dirname, '../../test/fixtures/events/local-day/iana.json'),
      'utf8',
    ),
  );
  for (const c of iana) {
    const [y, m, d] = c.date.split('-').map(Number);
    if (!c.start) {
      assert.throws(() => ev.localDayBounds({ year: y, month: m, day: d }, c.zone), RangeError);
      continue;
    }
    const b = ev.localDayBounds({ year: y, month: m, day: d }, c.zone);
    const jd = (a) => Date.UTC(a[0], a[1] - 1, a[2], a[3], a[4], a[5]) / 86400000 + 2440587.5;
    assert.ok(Math.abs(b.startUT - jd(c.start)) * 86400 < 1e-3, c.zone + c.date);
    assert.ok(Math.abs(b.endUT - jd(c.end)) * 86400 < 1e-3, c.zone + c.date);
    assert.equal(b.hours, c.hours);
    assert.equal(b.startOffset, c.startOffset);
    assert.equal(b.endOffset, c.endOffset);
    assert.ok(b.start > b.startUT && b.start - b.startUT < 0.002);
  }
  assert.throws(() => ev.localDayBounds({ year: 2026, month: 2, day: 30 }, 'UTC'), RangeError);
  const berlin = { latitude: 52.52, longitude: 13.405 };
  const day = ev.localDayBounds({ year: 2026, month: 3, day: 29 }, 'Europe/Berlin');
  const ours = ev.findAscendantSigns(day.start, day.end, berlin);
  assert.equal(ours[0].start, day.start);
  assert.equal(ours.at(-1).end, day.end);
  assert.throws(
    () => ev.findAscendantSigns(day.start, day.end, { latitude: 70, longitude: 0 }),
    RangeError,
  );
  const sd = ev.getSignsDuring(day.start, day.end);
  assert.equal(sd.length, 10);
  const moon = ev.findTransitPasses('Moon', 280, 90, 2, 2460310.5, 2460400.5);
  for (const p of moon)
    assert.ok(p.durationDays > 0.2 && p.durationDays < 0.5 && p.exact.length === 1);
});
