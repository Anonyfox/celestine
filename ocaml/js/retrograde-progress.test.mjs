import assert from 'node:assert/strict';
import test from 'node:test';
import {
  findRetrogradePeriods,
  getRetrogradeProgress,
  findStations,
  findCrossings,
  findAspectTimes,
  findHouseIngresses,
  findProgressedAspectTimes,
} from 'celestine/events';
import { housesFromSidereal } from 'celestine/houses';
import { toUT } from 'celestine/time';

test('April 2024 Mercury station bounds, midpoint, and equality on all four boundaries', () => {
  const window = { start: 2460380, end: 2460450 };
  const [p] = findRetrogradePeriods('Mercury', window);
  const a = p.begins.jd,
    b = p.ends.jd,
    mid = (a + b) / 2;
  assert.ok(Math.abs(a - 2460401.5) < 2 && Math.abs(b - 2460425.5) < 1);
  assert.ok(p.shadowStart < a && b < p.shadowEnd);
  for (const [tt, phase, percent] of [
    [p.shadowStart - 1, 'outside', 0],
    [p.shadowStart, 'pre_shadow', 0],
    [a, 'retrograde', 0],
    [mid, 'retrograde', 50],
    [b, 'retrograde', 100],
    [p.shadowEnd, 'post_shadow', 100],
    [p.shadowEnd + 1, 'outside', 100],
  ]) {
    const r = getRetrogradeProgress(p, tt);
    assert.equal(r.period, p);
    assert.equal(r.phase, phase);
    assert.ok(Math.abs(r.percentDone - percent) < 1e-8);
    assert.equal(r.midpointTT, mid);
    assert.equal(r.midpointUT, toUT(mid));
  }
  for (const tt of [p.shadowStart - 1, p.shadowStart, a, mid, b, p.shadowEnd]) {
    const r = getRetrogradeProgress('Mercury', tt, window);
    assert.deepEqual(r, getRetrogradeProgress(p, tt));
  }
  assert.equal(getRetrogradeProgress('Mercury', p.shadowEnd + 1, window), undefined);
  const r = getRetrogradeProgress('Mercury', mid);
  assert.equal(r.phase, 'retrograde');
  assert.ok(Math.abs(r.period.begins.jd - a) * 86400 < 0.1);
  assert.ok(Math.abs(r.percentDone - 50) < 0.001);
});

test('missing shadow data is distinct from being outside an observed shadow', () => {
  const [p] = findRetrogradePeriods('Mercury', { start: 2460401.5, end: 2460431.5 });
  assert.equal(p.shadowStart, undefined);
  assert.equal(p.shadowEnd, undefined);
  assert.equal(getRetrogradeProgress(p, p.begins.jd - 1).phase, 'unknown');
  assert.equal(getRetrogradeProgress(p, p.ends.jd + 1).phase, 'unknown');
  assert.equal(getRetrogradeProgress(p, p.begins.jd).phase, 'retrograde');
  for (const invalid of [
    { ...p, ends: p.begins },
    { ...p, begins: { ...p.begins, retrograde: false } },
    { ...p, begins: { ...p.begins, jd: 1e307 }, ends: { ...p.ends, jd: 1e308 } },
    { ...p, shadowStart: p.ends.jd },
    { ...p, shadowEnd: NaN },
  ]) {
    assert.throws(() => getRetrogradeProgress(invalid, p.begins.jd));
  }
  for (const body of ['Sun', 'Moon']) {
    assert.equal(getRetrogradeProgress(body, 2460414.5), undefined);
    assert.throws(() => getRetrogradeProgress(body, NaN));
  }
  assert.throws(() =>
    getRetrogradeProgress('Mercury', 2460414.5, { start: 2460420, end: 2460430 }),
  );
});

test('a slow planet retains its closing shadow when the first station is over 200 days old', () => {
  const p = getRetrogradeProgress('Saturn', 2460414.5).period;
  assert.ok(p.shadowEnd - p.begins.jd > 200);
  const r = getRetrogradeProgress('Saturn', p.shadowEnd);
  assert.equal(r.phase, 'post_shadow');
  assert.equal(r.period.begins.jd, p.begins.jd);
});

test('pruned point lookup agrees with complete station and shadow enumeration', () => {
  for (const [body, start, end] of [
    ['Mercury', 2460143.125, 2461355.625],
    ['Mars', 2460143.125, 2461355.625],
    ['Saturn', 2460143.125, 2461355.625],
    ['Chiron', 2378460.25, 2378837.125],
    ['TrueNorthNode', 2460300, 2460390],
  ]) {
    const interval = { start, end };
    const ps = findRetrogradePeriods(body, interval);
    for (const t of [
      ...Array.from({ length: 9 }, (_, i) => start + ((end - start) * i) / 8),
      ...ps
        .slice(0, 2)
        .flatMap((p) => [p.begins.jd, p.ends.jd, p.shadowStart, p.shadowEnd])
        .filter((t) => t !== undefined),
    ]) {
      const p =
        ps.find((p) => p.begins.jd <= t && t <= p.ends.jd) ??
        ps.find(
          (p) => (p.shadowStart <= t && t < p.begins.jd) || (p.ends.jd < t && t <= p.shadowEnd),
        ) ??
        ps.find((p) => p.begins.jd > t);
      assert.deepEqual(getRetrogradeProgress(body, t, interval), p && getRetrogradeProgress(p, t));
    }
  }
});

test('station tangencies own one instant in ordinary and secondary time, and never enter a house', () => {
  const birth = 2451545;
  for (const s of findStations('Mercury', 2460380, 2460450)) {
    const instant = s.jd,
      start = instant - 1,
      end = instant + 1;
    const sign = s.retrograde ? -1 : 1;
    const aspect = (longitude) => ({ moving: 'Mercury', target: { longitude }, aspect: 0 });
    const search = (delta) => findAspectTimes(aspect(s.target + sign * delta), { start, end });
    const [touch] = search(0);
    assert.deepEqual(search(0), [touch]);
    assert.equal(touch.jd, instant);
    assert.equal(touch.retrograde, false);
    assert.equal(search(1e-8).length, 2);
    assert.deepEqual(search(-1e-8), []);
    assert.deepEqual(
      findCrossings('Mercury', [s.target], start, end).map((x) => x.jd),
      [instant],
    );
    const ingress = (delta) =>
      findHouseIngresses(
        'Mercury',
        housesFromSidereal(s.target + sign * delta - 90, 0, 0, 'equal'),
        { start, end },
      );
    assert.deepEqual(ingress(0), []);
    assert.deepEqual(ingress(-1e-8), []);
    assert.equal(ingress(1e-8).length, 2);
    const target = birth + (toUT(instant) - birth) * 365.25;
    const projected = (start, end, delta = 0) =>
      findProgressedAspectTimes('Secondary', birth, aspect(s.target + sign * delta), {
        start,
        end,
      });
    const [hit] = projected(target - 365, target + 365);
    assert.equal(hit.symbolicTT, instant);
    assert.equal(hit.targetUT, target);
    assert.equal(hit.retrograde, false);
    assert.deepEqual(projected(target - 365, target), []);
    assert.deepEqual(projected(target, target + 365), [hit]);
    assert.deepEqual(projected(target - 365, target + 365, -1e-8), []);
    assert.equal(projected(target - 365, target + 365, 1e-8).length, 2);
  }
});
