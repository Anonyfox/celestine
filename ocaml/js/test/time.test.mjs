// Module 2 exam on the generated JS (mirrors ocaml/test/time_test.ml).
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { test } from 'node:test';
import {
  deltaTAt,
  fromJulianDate,
  toJulianCenturies,
  toJulianDate,
  toTT,
  toUT,
} from '../dist/time.js';

const root = resolve(import.meta.dirname, '../../..');

const leap = (g, y) => y % 4 === 0 && (!g || y % 100 !== 0 || y % 400 === 0);
const greg = (y, m, d) => y > 1582 || (y === 1582 && (m > 10 || (m === 10 && d >= 15)));
const length = (y, m) =>
  m === 2 ? (leap(greg(y, m, 1), y) ? 29 : 28) : [4, 6, 9, 11].includes(m) ? 30 : 31;
const next = ([y, m, d]) => {
  if (y === 1582 && m === 10 && d === 4) return [1582, 10, 15];
  if (d < length(y, m)) return [y, m, d + 1];
  return m < 12 ? [y, m + 1, 1] : [y + 1, 1, 1];
};
const prev = ([y, m, d]) => {
  if (y === 1582 && m === 10 && d === 15) return [1582, 10, 4];
  if (d > 1) return [y, m, d - 1];
  return m > 1 ? [y, m - 1, length(y, m - 1)] : [y - 1, 12, 31];
};
const before = (a, b) => a[0] - b[0] || a[1] - b[1] || a[2] - b[2];

test('calendar: every day 1000–3000 against a day-by-day oracle (Spec.Time.Calendar.round_trip)', () => {
  const visit = ([y, m, d], jd) => {
    assert.equal(toJulianDate({ year: y, month: m, day: d, hour: 12 }), jd, `${y}-${m}-${d}`);
    const c = fromJulianDate(jd + 0.25);
    assert.ok(c.year === y && c.month === m && c.day === d && c.hour === 18 && c.minute === 0);
  };
  let n = 0;
  for (let l = [2000, 1, 1], jd = 2451545; before(l, [3000, 12, 31]) <= 0; l = next(l), jd++, n++)
    visit(l, jd);
  for (
    let l = prev([2000, 1, 1]), jd = 2451544;
    before(l, [1000, 1, 1]) >= 0;
    l = prev(l), jd--, n++
  )
    visit(l, jd);
  assert.equal(n, 730845);
});

test('consumer contract: hour 84, timezone, J2000, record shape', () => {
  const a = toJulianDate({ year: 2026, month: 3, day: 1, hour: 84, minute: 0, second: 0 });
  assert.ok(Math.abs(a - toJulianDate({ year: 2026, month: 3, day: 4, hour: 12 })) < 1e-9);
  assert.equal(
    toJulianDate({ year: 2000, month: 1, day: 1, hour: 12, minute: 0, second: 0 }),
    2451545,
  );
  const z = toJulianDate({
    year: 2000,
    month: 1,
    day: 1,
    hour: 12,
    minute: 0,
    second: 0,
    timezone: -5,
  });
  assert.ok(Math.abs(z - (2451545 + 5 / 24)) < 1e-9);
  assert.deepEqual(Object.keys(fromJulianDate(2451545)), [
    'year',
    'month',
    'day',
    'hour',
    'minute',
    'second',
  ]);
  assert.equal(toJulianCenturies(2451545 + 36525), 1);
});

const tolerance = (y) => (y < 1800 ? 1 : y < 1900 ? 0.6 : y < 1955 ? 0.15 : 0.05);

const JOIN = 1660.5; // first USNO epoch agreeing with SMH within target (ocaml/gen/inputs/README.md)

test('ΔT: every USNO record point from the join within its precision target', () => {
  const dir = resolve(root, 'ocaml/test/fixtures/delta-t');
  const historic = JSON.parse(readFileSync(resolve(dir, 'historic_deltat.data.json'), 'utf8')).rows;
  const monthly = JSON.parse(readFileSync(resolve(dir, 'deltat.data.json'), 'utf8')).rows;
  let n = 0;
  for (const [y, dt] of historic.filter(([y]) => y < monthly[0][0]).concat(monthly)) {
    if (y < JOIN) continue;
    const e = Math.abs(deltaTAt(2451545 + (y - 2000) * 365.25) - dt);
    assert.ok(e <= tolerance(y) + 1e-9, `${y}: ${e}`);
    n++;
  }
  assert.equal(n, 1271);
});

test('ΔT 1000–1660: annual SMH 2016 Table S15 values within 1 s', () => {
  const rows = readFileSync(resolve(root, 'ocaml/gen/inputs/smh2016_table_s15.txt'), 'utf8')
    .split(/\r?\n/)
    .map((l) => l.trim().split(/\s+/).map(Number))
    .filter((r) => r.length === 7 && r.every(Number.isFinite));
  const spline = (y) => {
    const [, k0, k1, a0, a1, a2, a3] = rows.find(([, k0, k1]) => k0 <= y && y <= k1);
    const t = (y - k0) / (k1 - k0);
    return a0 + t * (a1 + t * (a2 + t * a3));
  };
  for (let y = 1000; y < JOIN; y++) {
    const e = Math.abs(deltaTAt(2451545 + (y - 2000) * 365.25) - spline(y));
    assert.ok(e <= 1 + 1e-4, `${y}: ${e}`);
  }
});

test('TT → UT → TT closes to an ulp over 1000–3000 (Spec.Time.inverse_two_steps)', () => {
  let worst = 0;
  for (let t = 2086302.5; t < 2817152.5; t += 0.731)
    worst = Math.max(worst, Math.abs(toTT(toUT(t)) - t));
  assert.ok(worst <= 1e-9, `${worst}`);
});
