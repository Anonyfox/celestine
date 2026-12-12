// Independent bracket enumeration over the public position function. This checks
// event completeness separately from the astronomical accuracy of the positions.
import assert from 'node:assert/strict';
import { getPosition } from '../../js/dist/ephemeris.js';
import { findStations, findCrossings } from '../../js/dist/events.js';

const principal = (x) => (((x % 360) + 540) % 360) - 180;
let total = 0,
  worstSeconds = 0;
for (const start of [2390483.379, 2435120.429, 2490678.193]) {
  const end = start + 730;
  for (const [body, other, target] of [
    ['Mercury'],
    ['Venus'],
    ['Mars'],
    ['Saturn'],
    ['Pluto'],
    ['Moon', 'Mercury', 117],
    ['Mercury', 'Saturn', 63],
    ['Jupiter', 'Saturn', 0],
  ]) {
    const value = (t) =>
      other
        ? principal(getPosition(body, t).longitude - getPosition(other, t).longitude - target)
        : getPosition(body, t).longitudeSpeed;
    const roots = [];
    let left = start,
      f = value(start);
    for (let right = start + 0.25; right <= end; right += 0.25) {
      const g = value(right);
      if (f < 0 !== g < 0 && (!other || Math.abs(g - f) < 180)) {
        let a = left,
          b = right;
        for (let i = 0; i < 48; i++) {
          const m = a + (b - a) * 0.5;
          if (m === a || m === b) break;
          if (value(m) < 0 === f < 0) a = m;
          else b = m;
        }
        roots.push(a + (b - a) * 0.5);
      }
      f = g;
      left = right;
    }
    const hits = other
      ? findCrossings(body, [target], start, end, { relativeTo: other })
      : findStations(body, start, end);
    assert.equal(hits.length, roots.length, JSON.stringify([start, body, other]));
    roots.forEach((r, i) => {
      worstSeconds = Math.max(worstSeconds, Math.abs(hits[i].jd - r) * 86400);
    });
    total += roots.length;
  }
}
console.log(
  '24 searches, independently bracketed roots',
  total,
  'max epoch difference in seconds',
  worstSeconds,
);
