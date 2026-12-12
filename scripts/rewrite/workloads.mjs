// Cold-per-call workloads: main's TypeScript build (dist/) vs the rewrite (ocaml/js/dist/).
// Each workload gets a fresh array of varying inputs; every call computes from scratch.
// Add workloads when a rung ships the matching function. The bench fails if the rewrite's
// median per call is not below main's.
//
// Shape: {
//   name,                          // main's perf name where one exists (budgets.json perf)
//   inputs(rand) -> any[],         // 1024 varying inputs from a seeded rand() in [0,1)
//   main(mainModule) -> (x) => r,  // mainModule = await import('dist/index.js'); for internal
//                                  // helpers main does not export, main's code inlined verbatim
//                                  // with its source location
//   rewrite(dist) -> (x) => r,     // dist = { [entry]: module } from ocaml/js/dist
// }
const many = (rand, f) => Array.from({ length: 1024 }, () => f(rand));

export const workloads = [
  {
    name: 'numerics.normDeg',
    inputs: (rand) => many(rand, (r) => (r() * 2 - 1) * 1e4),
    // src/houses/house-utils.ts:28 (same body in 8 places in main)
    main: () => (degrees) => ((degrees % 360) + 360) % 360,
    rewrite: (d) => d.numerics.normDeg,
  },
  {
    name: 'numerics.sinCos16 (multiples of one angle)',
    inputs: (rand) => many(rand, (r) => (r() * 2 - 1) * Math.PI),
    // main evaluates every multiple with its own Math.sin/Math.cos (e.g. src/ephemeris/moon.ts)
    main: () => (x) => {
      const sn = new Float64Array(16);
      const cs = new Float64Array(16);
      for (let k = 0; k < 16; k++) {
        sn[k] = Math.sin(k * x);
        cs[k] = Math.cos(k * x);
      }
      return sn[15] + cs[15];
    },
    rewrite: (d) => {
      const f = d.numerics.sinCosMultiples;
      return (x) => {
        const sn = new Float64Array(16);
        const cs = new Float64Array(16);
        f(Math.sin(x), Math.cos(x), 16, sn, cs);
        return sn[15] + cs[15];
      };
    },
  },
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

// Size comparisons: named imports from main's ESM build vs the rewrite's entry (gzip-9, minified).
// Reported by rewrite:check; not a gate.
const pairs = (names, mainPath, entry) => ({
  main: `export { ${names} } from './dist/${mainPath}';`,
  rewrite: `export { ${names} } from './ocaml/js/dist/${entry}.js';`,
});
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
