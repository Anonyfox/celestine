// Completeness cross-check from public topocentric vectors on a ten-minute grid.
// Reuse each body's observation across pairs, independently of the search grid.
import assert from 'node:assert/strict';
import { observeBody } from 'celestine/ephemeris';
import { findClosestApproaches } from 'celestine/events';

const bodies = [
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
];
const site = { latitude: 51.4779, longitude: -0.0015, elevation: 46 };
const start = 2459921.5,
  end = start + 64,
  cadence = 144;
const pairs = bodies.flatMap((first, i) =>
  bodies.slice(i + 1).map((second) => ({ first, second, brackets: [] })),
);
function angle(a, b) {
  return Math.atan2(
    Math.hypot(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x),
    a.x * b.x + a.y * b.y + a.z * b.z,
  );
}
for (let k = -2; k <= (end - start) * cadence + 2; k++) {
  const t = start + k / cadence;
  const vectors = Object.fromEntries(
    bodies.map((body) => [body, observeBody(body, t, site).vector]),
  );
  for (const p of pairs) {
    const value = angle(vectors[p.first], vectors[p.second]);
    if (p.middle <= p.left && p.middle < value) p.brackets.push([start + (k - 2) / cadence, t]);
    p.left = p.middle;
    p.middle = value;
  }
}
let total = 0;
for (const { first, second, brackets } of pairs) {
  const found = findClosestApproaches(first, second, start, end, site);
  const expected = brackets.filter(([a, b]) => (a + b) / 2 >= start && (a + b) / 2 < end);
  assert.equal(found.length, expected.length, first + ' / ' + second);
  for (const [i, { jd }] of found.entries())
    assert.ok(jd >= expected[i][0] && jd <= expected[i][1], first + ' / ' + second);
  total += found.length;
}
console.log(
  pairs.length,
  'physical pairs,',
  total,
  'local minima in 64 days, all inside independent ten-minute sampling brackets',
);
