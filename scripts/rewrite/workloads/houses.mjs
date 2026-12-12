import { many, pairs } from './_helpers.mjs';

// One chart frame per call: local sidereal time, obliquity, latitude; the quadrant systems take
// main's (ascendant, midheaven, latitude, obliquity), precomputed by main for both sides.
const frame = (r, maxLat) => {
  const lst = r() * 360;
  const eps = 22 + r() * 3;
  const lat = (r() * 2 - 1) * maxLat;
  return { lst, eps, lat };
};
const withAngles = (rand, maxLat, minLat = 0) =>
  many(rand, (r) => {
    const f = frame(r, maxLat - minLat);
    f.lat = Math.sign(f.lat) * (minLat + Math.abs(f.lat));
    // ASC/MC by the same closed forms as main (src/houses/angles.ts)
    const t = (f.lst * Math.PI) / 180;
    const e = (f.eps * Math.PI) / 180;
    const p = (f.lat * Math.PI) / 180;
    const a =
      (Math.atan2(Math.cos(t), -(Math.sin(e) * Math.tan(p) + Math.cos(e) * Math.sin(t))) * 180) /
      Math.PI;
    const m = (Math.atan2(Math.sin(t), Math.cos(t) * Math.cos(e)) * 180) / Math.PI;
    f.asc = (a + 360) % 360;
    f.mc = (m + 360) % 360;
    return f;
  });

const quadrant = (fn, maxLat, minLat) => ({
  name: `houses.${fn}${minLat ? ` (|φ| ${minLat}–${maxLat}°)` : ''}`,
  inputs: (rand) => withAngles(rand, maxLat, minLat),
  main: (m) => {
    const f = m.houses[fn];
    return (x) => f(x.asc, x.mc, x.lat, x.eps);
  },
  rewrite: (d) => {
    const f = d.houses[fn];
    return (x) => f(x.asc, x.mc, x.lat, x.eps);
  },
});

export const workloads = [
  {
    name: 'houses.calculateMidheaven',
    inputs: (rand) => many(rand, (r) => frame(r, 66)),
    main: (m) => (x) => m.houses.calculateMidheaven(x.lst, x.eps),
    rewrite: (d) => (x) => d.houses.calculateMidheaven(x.lst, x.eps),
  },
  {
    name: 'houses.calculateAscendant',
    inputs: (rand) => many(rand, (r) => frame(r, 66)),
    main: (m) => (x) => m.houses.calculateAscendant(x.lst, x.eps, x.lat),
    rewrite: (d) => (x) => d.houses.calculateAscendant(x.lst, x.eps, x.lat),
  },
  {
    name: 'houses.calculateAngles',
    inputs: (rand) => many(rand, (r) => frame(r, 66)),
    main: (m) => (x) => m.houses.calculateAngles(x.lst, x.eps, x.lat),
    rewrite: (d) => (x) => d.houses.calculateAngles(x.lst, x.eps, x.lat),
  },
  quadrant('placidusHouses', 60),
  quadrant('placidusHouses', 65, 60),
  quadrant('kochHouses', 60),
  quadrant('regiomontanusHouses', 66),
  quadrant('campanusHouses', 66),
  quadrant('porphyryHouses', 66),
  {
    name: 'houses.equalHouses',
    inputs: (rand) => many(rand, (r) => r() * 360),
    main: (m) => m.houses.equalHouses,
    rewrite: (d) => d.houses.equalHouses,
  },
  {
    name: 'houses.wholeSignHouses',
    inputs: (rand) => many(rand, (r) => r() * 360),
    main: (m) => m.houses.wholeSignHouses,
    rewrite: (d) => d.houses.wholeSignHouses,
  },
];

const all =
  'calculateAngles, calculateAscendant, calculateMidheaven, campanusHouses, equalHouses, kochHouses, placidusHouses, porphyryHouses, regiomontanusHouses, wholeSignHouses';
export const sizes = [
  { name: 'houses: calculateAngles', ...pairs('calculateAngles', 'houses/index.js', 'houses') },
  { name: 'houses: placidusHouses', ...pairs('placidusHouses', 'houses/index.js', 'houses') },
  { name: 'houses: kochHouses', ...pairs('kochHouses', 'houses/index.js', 'houses') },
  {
    name: 'houses: regiomontanusHouses',
    ...pairs('regiomontanusHouses', 'houses/index.js', 'houses'),
  },
  { name: 'houses: shared surface', ...pairs(all, 'houses/index.js', 'houses') },
];
