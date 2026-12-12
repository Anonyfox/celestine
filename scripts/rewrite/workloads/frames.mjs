import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { many, pairs } from './_helpers.mjs';

// main's internal 13-term nutation in longitude (not exported publicly; same build)
const mainNutation = await import(
  pathToFileURL(resolve(import.meta.dirname, '../../../dist/ephemeris/nutation.js')).href
).catch(() => null);
const jds = (rand) => many(rand, (r) => 2086302.5 + r() * 730850);

export const workloads = [
  {
    name: 'frames.greenwichMeanSiderealTime',
    inputs: jds,
    main: (m) => m.time.greenwichMeanSiderealTime,
    rewrite: (d) => d.time.greenwichMeanSiderealTime,
  },
  {
    name: 'frames.meanObliquity(T)',
    inputs: (rand) => many(rand, (r) => r() * 20 - 10),
    main: (m) => m.houses.meanObliquity,
    rewrite: (d) => d.houses.meanObliquity,
  },
  ...(mainNutation
    ? [
        {
          name: 'frames.nutation (main: Δψ only, 13 terms)',
          inputs: jds,
          main: () => (jd) => mainNutation.nutationInLongitude((jd - 2451545) / 36525),
          rewrite: (d) => d.time.nutation,
        },
      ]
    : []),
];

export const sizes = [
  {
    name: 'time: greenwichMeanSiderealTime',
    ...pairs('greenwichMeanSiderealTime', 'time/index.js', 'time'),
  },
  { name: 'houses: meanObliquity', ...pairs('meanObliquity', 'houses/index.js', 'houses') },
];
