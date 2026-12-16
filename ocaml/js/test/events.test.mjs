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
const main = existsSync(resolve(root, 'node_modules/celestine-main/dist/events/index.js'))
  ? await import(resolve(root, 'node_modules/celestine-main/dist/events/index.js'))
  : null;
const needMain = { skip: main ? false : 'main build missing (npm ci installs celestine-main)' };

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
  assert.throws(
    () => ev.findAspectTimes('Sun', 'Mars', T0, T0 + 10, { angles: [200] }),
    RangeError,
  );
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

test(
  'eclipses: one-to-one with main 2019–2030, next/previous, local circumstances',
  needMain,
  () => {
    const ours = ev.findEclipses(2458600, 2463100);
    const theirs = main.findEclipses(2458600, 2463100);
    assert.equal(ours.length, theirs.length);
    ours.forEach((e, k) => {
      assert.equal(e.kind, theirs[k].kind);
      assert.equal(e.type, theirs[k].type);
      assert.ok(Math.abs(e.jd - theirs[k].jd) * 86400 < 30);
      assert.ok(Math.abs(e.gamma - theirs[k].gamma) < 1e-3);
    });
    const next = ev.findNextEclipse(ours[3].jd);
    assert.equal(next.jd, ours[4].jd);
    assert.equal(ev.findPreviousEclipse(ours[4].jd).jd, ours[3].jd);
    assert.equal(ev.findNextEclipse(ours[3].jd, { kinds: ['lunar'] }).kind, 'lunar');
    const aug = ours.find((e) => e.kind === 'solar' && Math.abs(e.jd - 2461265.24) < 0.1);
    const leon = ev.getSolarEclipseLocal(aug, { latitude: 42.5987, longitude: -5.5671 });
    assert.equal(leon.localType, 'total');
    assert.ok(
      leon.partialBegin.jd < leon.centralBegin.jd && leon.centralEnd.jd < leon.partialEnd.jd,
    );
    assert.ok(leon.duration > 60 && leon.duration < 120);
    const sydney = ev.getSolarEclipseLocal(aug.jd, { latitude: -33.87, longitude: 151.21 });
    assert.equal(sydney.localType, 'none');
    assert.equal(sydney.partialBegin, null);
    const mar = ours.find((e) => e.kind === 'lunar' && e.type === 'total');
    const hon = ev.getLunarEclipseLocal(mar, { latitude: 21.3, longitude: -157.86 });
    assert.ok(hon.visibleDuringUmbral && hon.durations.total > 0);
    assert.throws(() => ev.getSolarEclipseLocal(mar, { latitude: 0, longitude: 0 }), RangeError);
  },
);

test(
  'local days (IANA fixture), ascendant signs, signs during, transit passes',
  needMain,
  async () => {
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
    const theirs = main.findAscendantSigns(day.start, day.end, berlin.latitude, berlin.longitude);
    assert.equal(ours.length, theirs.length);
    ours.forEach((x, k) => {
      assert.equal(x.sign, theirs[k].sign);
      assert.ok(Math.abs(x.end - theirs[k].end) * 86400 < 0.05);
    });
    assert.equal(ours[0].start, day.start);
    assert.equal(ours.at(-1).end, day.end);
    assert.throws(
      () => ev.findAscendantSigns(day.start, day.end, { latitude: 70, longitude: 0 }),
      RangeError,
    );
    const sd = ev.getSignsDuring(day.start, day.end);
    const msd = main.getSignsDuring(day.start, day.end);
    assert.equal(sd.length, 10);
    sd.forEach((x, k) => {
      assert.equal(x.startSign, msd[k].startSign);
      assert.equal(x.endSign, msd[k].endSign);
      assert.equal(x.ingresses.length, msd[k].ingresses.length);
    });
    const passes = ev.findTransitPasses('Saturn', 0, 0, 2, 2460310.5, 2461041.5);
    const mp = main.findTransitPasses('Saturn', 0, 0, 2, 2460310.5, 2461041.5);
    assert.equal(passes.length, mp.length);
    passes.forEach((p, k) => {
      assert.equal(p.exact.length, mp[k].exactJDs.length);
      assert.ok(
        Math.abs(p.enterJD - mp[k].enterOrbJD) < 0.01 &&
          Math.abs(p.leaveJD - mp[k].leaveOrbJD) < 0.01,
      );
      assert.equal(p.retrograde, mp[k].hasRetrogradePass);
    });
    const moon = ev.findTransitPasses('Moon', 280, 90, 2, 2460310.5, 2460400.5);
    for (const p of moon)
      assert.ok(p.durationDays > 0.2 && p.durationDays < 0.5 && p.exact.length === 1);
  },
);
