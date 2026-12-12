import { many } from './_helpers.mjs';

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
];
export const sizes = [];
