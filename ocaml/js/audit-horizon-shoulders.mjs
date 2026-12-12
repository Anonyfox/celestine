// Exercise the event solver independently of the physical DE440 comparison.
// At a high latitude there can be three crossings on one apparently
// monotone limb when daily rotation and changing declination almost cancel.
import assert from 'node:assert/strict';
import { observeBody } from 'celestine/ephemeris';
import { findAltitudeCrossings } from 'celestine/events';

let cases = 0;
for (let i = 0; i < 120; i++) {
  const body = ['Sun', 'Moon', 'Venus'][i % 3];
  const tt = 2451545 + Math.round(17.37 * i) + ((i * 13) % 31) / 256;
  const hemisphere = i % 2 ? -1 : 1;
  const observer = { latitude: hemisphere * 90, longitude: 0 };
  const at = (t) => observeBody(body, t, observer);
  const drift = (at(tt + 0.02).altitude - at(tt - 0.02).altitude) / 0.04;
  if (Math.abs(drift) < 0.05) continue;

  // Near quadrature the rotational contribution to the altitude rate
  // is largest. Choose the latitude where it just exceeds the polar drift.
  const sign = Math.sign(drift);
  for (let k = 0; k < 4; k++)
    observer.longitude = ((observer.longitude + 90 * sign - at(tt).hourAngle + 540) % 360) - 180;
  const minutesPerDay = 1440;
  let low = 86,
    high = 90;
  for (let k = 0; k < 32; k++) {
    observer.latitude = (hemisphere * (low + high)) / 2;
    const rate = (at(tt + 1 / minutesPerDay).altitude - at(tt - 1 / minutesPerDay).altitude) * 720;
    if (rate * sign > -(0.001 + (i % 10) * 0.001) * Math.abs(drift))
      high = Math.abs(observer.latitude);
    else low = Math.abs(observer.latitude);
  }
  observer.latitude = (hemisphere * (low + high)) / 2;
  const times = Array.from({ length: 361 }, (_, j) => tt + (j - 180) / minutesPerDay);
  const heights = times.map((t) => at(t).altitude);
  const turns = heights.filter(
    (v, j) => j > 0 && j + 1 < heights.length && (v - heights[j - 1]) * (heights[j + 1] - v) < 0,
  );
  if (turns.length !== 2) continue;
  const level = (turns[0] + turns[1]) / 2;
  const reference = [];
  for (let k = 1; k < heights.length; k++)
    if ((heights[k] - level) * (heights[k - 1] - level) < 0)
      reference.push(heights[k] > level ? 'rise' : 'set');
  if (reference.length !== 3) continue;
  const actual = findAltitudeCrossings(body, observer, times[0], times.at(-1), level);
  assert.deepEqual(
    actual.events.map((e) => e.kind),
    reference,
    body + ' at TT ' + tt,
  );
  cases++;
}
assert.ok(cases >= 100);
console.log(cases + ' polar trajectories, ' + cases * 3 + ' horizon crossings');
