import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { many } from './_helpers.mjs';

// main's internal 13-term nutation in longitude (not exported publicly; same build)
const mainNutation = await import(
  pathToFileURL(
    resolve(import.meta.dirname, '../../../node_modules/celestine-main/dist/ephemeris/nutation.js'),
  ).href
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
    name: 'frames.obliquityOfEcliptic / meanObliquity (JD)',
    inputs: (rand) => many(rand, (r) => 2451545 + (r() * 20 - 10) * 36525),
    main: (m) => m.houses.obliquityOfEcliptic,
    rewrite: (d) => d.time.meanObliquity,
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

export const sizes = [];
