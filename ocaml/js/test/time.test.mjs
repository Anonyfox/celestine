// Module 2 exam on the generated JS (mirrors ocaml/test/time_test.ml).
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { test } from 'node:test';
import {
  deltaTAt,
  fromJulianDate,
  julianDate,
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
    assert.equal(julianDate(y, m, d, 12), jd, `${y}-${m}-${d}`);
    const c = fromJulianDate(jd + 0.25);
    assert.ok(c.year === y && c.month === m && c.day === d && c.hour === 18 && c.minute === 0);
  };
  let n = 0;
  for (let l = [2000, 1, 1], jd = 2451545; before(l, [3000, 12, 31]) <= 0; l = next(l), jd++, n++)
    visit(l, jd);
  for (let l = prev([2000, 1, 1]), jd = 2451544; before(l, [1000, 1, 1]) >= 0; l = prev(l), jd--, n++)
    visit(l, jd);
  assert.equal(n, 730845);
});

test('consumer contract: hour 84, timezone, J2000, record shape', () => {
  const a = toJulianDate({ year: 2026, month: 3, day: 1, hour: 84, minute: 0, second: 0 });
  assert.ok(Math.abs(a - julianDate(2026, 3, 4, 12)) < 1e-9);
  assert.equal(toJulianDate({ year: 2000, month: 1, day: 1, hour: 12, minute: 0, second: 0 }), 2451545);
  const z = toJulianDate({ year: 2000, month: 1, day: 1, hour: 12, minute: 0, second: 0, timezone: -5 });
  assert.ok(Math.abs(z - (2451545 + 5 / 24)) < 1e-9);
  assert.deepEqual(Object.keys(fromJulianDate(2451545)), ['year', 'month', 'day', 'hour', 'minute', 'second']);
  assert.equal(toJulianCenturies(2451545 + 36525), 1);
});

const tolerance = (y) => (y < 1800 ? 1 : y < 1900 ? 0.6 : y < 1955 ? 0.15 : 0.05);

test('ΔT: every USNO record point within its precision target', () => {
  const dir = resolve(root, 'src/time/__fixtures__/delta-t');
  const historic = JSON.parse(readFileSync(resolve(dir, 'historic_deltat.data.json'), 'utf8')).rows;
  const monthly = JSON.parse(readFileSync(resolve(dir, 'deltat.data.json'), 'utf8')).rows;
  let n = 0;
  for (const [y, dt] of historic.filter(([y]) => y < monthly[0][0]).concat(monthly)) {
    const e = Math.abs(deltaTAt(2451545 + (y - 2000) * 365.25) - dt);
    assert.ok(e <= tolerance(y) + 1e-9, `${y}: ${e}`);
    n++;
  }
  assert.equal(n, 1278);
});

test('TT → UT → TT closes to an ulp over 1000–3000 (Spec.Time.inverse_two_steps)', () => {
  let worst = 0;
  for (let t = 2086302.5; t < 2817152.5; t += 0.731) worst = Math.max(worst, Math.abs(toTT(toUT(t)) - t));
  assert.ok(worst <= 1e-9, `${worst}`);
});
