import { many, pairs } from './_helpers.mjs';

export const workloads = [
  {
    name: 'time.toJulianDate',
    inputs: (rand) =>
      many(rand, (r) => ({
        year: 1000 + Math.floor(r() * 2001),
        month: 1 + Math.floor(r() * 12),
        day: 1 + Math.floor(r() * 28),
        hour: Math.floor(r() * 24),
        minute: Math.floor(r() * 60),
        second: r() * 60,
        timezone: Math.round(r() * 24 - 12),
      })),
    main: (m) => m.time.toJulianDate,
    rewrite: (d) => d.time.toJulianDate,
  },
  {
    name: 'time.fromJulianDate',
    inputs: (rand) => many(rand, (r) => 2086302.5 + r() * 730850),
    main: (m) => m.time.fromJulianDate,
    rewrite: (d) => d.time.fromJulianDate,
  },
  {
    name: 'time.deltaTAt (1000–3000)',
    inputs: (rand) => many(rand, (r) => 2086302.5 + r() * 730850),
    main: (m) => m.time.deltaTAt,
    rewrite: (d) => d.time.deltaTAt,
  },
  {
    name: 'time.deltaTAt (1657–2026 record)',
    inputs: (rand) => many(rand, (r) => 2326264.25 + r() * 134800),
    main: (m) => m.time.deltaTAt,
    rewrite: (d) => d.time.deltaTAt,
  },
  {
    name: 'time.toTT',
    inputs: (rand) => many(rand, (r) => 2086302.5 + r() * 730850),
    main: (m) => m.time.toTT,
    rewrite: (d) => d.time.toTT,
  },
  {
    name: 'time.toUT',
    inputs: (rand) => many(rand, (r) => 2086302.5 + r() * 730850),
    main: (m) => m.time.toUT,
    rewrite: (d) => d.time.toUT,
  },
];

export const sizes = [
  { name: 'time: toJulianDate', ...pairs('toJulianDate', 'time/index.js', 'time') },
  { name: 'time: fromJulianDate', ...pairs('fromJulianDate', 'time/index.js', 'time') },
  { name: 'time: deltaTAt', ...pairs('deltaTAt', 'time/index.js', 'time') },
  { name: 'time: toTT + toUT', ...pairs('toTT, toUT', 'time/index.js', 'time') },
  {
    name: 'time: shared surface',
    ...pairs(
      'toJulianDate, julianDate, fromJulianDate, toJulianCenturies, fromJulianCenturies, deltaTAt, toTT, toUT',
      'time/index.js',
      'time',
    ),
  },
];
