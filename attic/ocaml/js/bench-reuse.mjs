// Compare repeated public calls with reuse at the same epoch or configuration.
import assert from 'node:assert/strict';
import { aspectMatcher, findMatchingAspects } from 'celestine/aspects';
import { observeBody, observerAtInstant } from 'celestine/ephemeris';
import { asUT, resolveInstant } from 'celestine/time';

const options = {
  aspectTypes: ['conjunction', 'square', 'trine', 'opposition'],
  orbs: { trine: 10 },
};
const matcher = aspectMatcher(options);
const site = { latitude: 69, longitude: 10 };
const instants = Array.from({ length: 64 }, (_, i) => resolveInstant(asUT(2451545 + i)));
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
];
function sky(i, shared) {
  const instant = instants[i & 63];
  const observe = shared
    ? observerAtInstant(instant, site)
    : (body) => observeBody(body, instant.tt, site);
  let sum = 0;
  for (const body of bodies) sum += observe(body).altitude;
  return sum;
}
for (const [label, n, one, reuse] of [
  [
    'orb matching',
    131072,
    (i) => findMatchingAspects(i % 181, options).length,
    (i) => matcher.matching(i % 181).length,
  ],
  ['ten horizontal positions', 256, (i) => sky(i, false), (i) => sky(i, true)],
]) {
  const samples = [[], []];
  for (let i = 0; i < 181; i++) assert.ok(Math.abs(one(i) - reuse(i)) < 1e-8);
  let reference;
  for (let r = 0; r < 15; r++)
    for (const k of r % 2 ? [1, 0] : [0, 1]) {
      const f = k ? reuse : one;
      let sum = 0;
      const start = performance.now();
      for (let i = 0; i < n; i++) sum += f(i);
      const ns = ((performance.now() - start) * 1e6) / n;
      reference ??= sum;
      assert.ok(Math.abs(sum - reference) / n < 1e-8);
      if (r) samples[k].push(ns);
    }
  console.log(
    process.version,
    label,
    'ns per call or ten-body batch, repeated/reused',
    ...samples.map((a) => {
      a.sort((x, y) => x - y);
      return ((a[6] + a[7]) / 2).toFixed(2);
    }),
  );
}
