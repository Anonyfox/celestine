// Compare two public ephemeris builds with the same underlying position model.
// The historical Fourier audit remains the pass/fail check for its own envelope.
import assert from 'node:assert/strict';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import * as current from 'celestine/ephemeris';

if (!process.argv[2]) throw Error('Expected the previous ephemeris.js');
const previous = await import(pathToFileURL(resolve(process.argv[2])).href);
const dense = process.argv.includes('--dense');
const dates = dense
  ? Array.from({ length: 8192 }, (_, i) => 2378497 + (146097 * i) / 8191)
  : Array.from({ length: 4097 }, (_, i) => 2451545 + 365250 * (i / 4096 - 0.5));
if (!dense) {
  for (let i = 0; i <= 4; i++) {
    const tt = 2451545 + 365250 * 0.201 * ((2 * i) / 4 - 1);
    dates.push(tt - 1e-5, tt, tt + 1e-5);
  }
}

function fourthOrder(body, tt, includeNutation) {
  const options = { includeSpeed: false, includeNutation };
  function centered(step) {
    const right = current.getPosition(body, tt + step, options).longitude;
    const left = current.getPosition(body, tt - step, options).longitude;
    return (((right - left + 540) % 360) - 180) / (2 * step);
  }
  return (step) => (4 * centered(step) - centered(2 * step)) / 3;
}

for (const body of dense ? ['Venus', 'Mars', 'Saturn', 'Neptune'] : ['Venus', 'Mars', 'Saturn', 'Moon']) {
  let worst, flags = 0;
  let previousFourthOrderMax = 0, currentFourthOrderMax = 0;
  for (const [i, tt] of dates.entries()) {
    for (const includeNutation of dense ? [false, true] : [Boolean(i % 2)]) {
      const options = { includeNutation };
      const a = previous.getPosition(body, tt, options), b = current.getPosition(body, tt, options);
      for (const field of ['longitude', 'latitude', 'distance']) assert.equal(a[field], b[field]);
      flags += Number(a.isRetrograde !== b.isRetrograde);
      const shift = Math.abs(b.longitudeSpeed - a.longitudeSpeed) * 3600;
      if (!worst || shift > worst.shift)
        worst = { tt, includeNutation, shift, previous: a.longitudeSpeed, current: b.longitudeSpeed };
      if (dense && i % 8 === 0) {
        const ref = fourthOrder(body, tt, includeNutation)(1 / 32);
        previousFourthOrderMax = Math.max(previousFourthOrderMax, Math.abs(a.longitudeSpeed - ref));
        currentFourthOrderMax = Math.max(currentFourthOrderMax, Math.abs(b.longitudeSpeed - ref));
      }
    }
  }
  const fourth = fourthOrder(body, worst.tt, worst.includeNutation);
  const errors = [1 / 16, 1 / 32, 1 / 64, 1 / 128].map((h) => {
    const rate = (16 * fourth(h) - fourth(2 * h)) / 15;
    return { h, rate, previousMicroarcsecPerDay: (worst.previous - rate) * 3.6e9,
      currentMicroarcsecPerDay: (worst.current - rate) * 3.6e9 };
  });
  const result = { body, epochs: dates.length, flags, worst, errors };
  if (dense) Object.assign(result, { previousFourthOrderMax, currentFourthOrderMax });
  console.log(JSON.stringify(result));
}
