// Check every daily alignment of the eight-day Moon cadence over its enabled
// interval. Accumulate principal daily increments so a wrapped endpoint alone
// cannot hide an extra turn. This is a grid audit, not a continuous bound.
import assert from 'node:assert/strict';
import { atTT } from 'celestine/ephemeris';

const targets = [
  null,
  'Sun',
  'Mercury',
  'Venus',
  'Mars',
  'Jupiter',
  'Saturn',
  'Uranus',
  'Neptune',
  'Pluto',
];
const previous = new Float64Array(targets.length);
const total = new Float64Array(targets.length);
const history = Array.from({ length: 8 }, () => new Float64Array(targets.length));
let min = Infinity,
  max = 0,
  count = 0;
const start = 2378497,
  end = 2524594;
let previousSign,
  lastStation,
  minStationGap = Infinity,
  stations = 0;
for (let jd = start; jd <= end; jd++) {
  const epoch = atTT(jd);
  const mercury = epoch.position('Mercury');
  if (previousSign !== undefined && mercury.isRetrograde !== previousSign) {
    if (lastStation !== undefined) minStationGap = Math.min(minStationGap, jd - lastStation);
    lastStation = jd;
    stations++;
  }
  previousSign = mercury.isRetrograde;
  const moon = epoch.position('Moon').longitude;
  const slot = history[(jd - start) % 8];
  for (const [i, target] of targets.entries()) {
    const angle = moon - (target ? epoch.position(target).longitude : 0);
    if (jd > start) {
      const advance = ((angle - previous[i] + 900) % 360) - 180;
      min = Math.min(min, advance);
      total[i] += advance;
    }
    if (jd >= start + 8) {
      max = Math.max(max, total[i] - slot[i]);
      count++;
    }
    previous[i] = angle;
    slot[i] = total[i];
  }
}
console.log({
  mercuryStationBrackets: stations,
  minimumMercuryStationGapDays: minStationGap,
  windows: count,
  minimumDailyAdvanceDegrees: min,
  maximumEightDayAdvanceDegrees: max,
});
assert.ok(min > 0 && max < 180 && minStationGap > 9);
