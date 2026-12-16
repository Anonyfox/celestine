import { many, pairs } from './_helpers.mjs';

// 1000–3000 CE in TT (the rewrite's planetary span); main's VSOP87 theories accept any date
const jd = (r) => 2086310.5 + r() * 730000;
const one = (name) => ({
  name: `ephemeris.get${name}Position`,
  inputs: (rand) => many(rand, jd),
  main: (m) => m.ephemeris[`get${name}Position`],
  rewrite: (d) => d.ephemeris[`get${name}Position`],
});
const noSpeed = (name) => ({
  name: `ephemeris.get${name}Position (includeSpeed: false)`,
  inputs: (rand) => many(rand, jd),
  main: (m) => {
    const f = m.ephemeris[`get${name}Position`];
    const o = { includeSpeed: false };
    return (x) => f(x, o);
  },
  rewrite: (d) => {
    const f = d.ephemeris[`get${name}Position`];
    const o = { includeSpeed: false };
    return (x) => f(x, o);
  },
});
const PLANETS = [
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

const point = (fn) => ({
  name: `ephemeris.${fn}`,
  inputs: (rand) => many(rand, jd),
  main: (m) => m.ephemeris[fn],
  rewrite: (d) => d.ephemeris[fn],
});

export const workloads = [
  ...[
    'Sun',
    'Moon',
    'Mercury',
    'Venus',
    'Mars',
    'Jupiter',
    'Saturn',
    'Uranus',
    'Neptune',
    'Pluto',
  ].map(one),
  ...['getMeanNode', 'getTrueNode', 'getMeanLilith', 'getTrueLilith'].map(point),
  ...['Sun', 'Mars', 'Saturn'].map(noSpeed),
  {
    name: 'ephemeris.getAllPositions (main default set: Sun … Pluto, nodes, Lilith, small bodies)',
    inputs: (rand) => many(rand, (r) => 2305447.5 + r() * 328700),
    main: (m) => {
      const f = m.ephemeris.getAllPositions;
      return (x) => f(x);
    },
    rewrite: (d) => {
      const f = d.ephemeris.getAllPositions;
      return (x) => f(x);
    },
  },
  {
    name: 'ephemeris.getAllPositions (Sun … Pluto)',
    inputs: (rand) => many(rand, jd),
    main: (m) => {
      const f = m.ephemeris.getAllPositions;
      return (x) => f(x, PLANETS);
    },
    rewrite: (d) => {
      const f = d.ephemeris.getAllPositions;
      return (x) => f(x, PLANETS);
    },
  },
];

export const sizes = [
  {
    name: 'ephemeris: shared surface',
    ...pairs(
      'getSunPosition, getMercuryPosition, getVenusPosition, getMarsPosition, getJupiterPosition, getSaturnPosition, getUranusPosition, getNeptunePosition, getPlutoPosition, getChironPosition, getCeresPosition, getPallasPosition, getJunoPosition, getVestaPosition, getPosition, getAllPositions, isRetrograde',
      'ephemeris/index.js',
      'ephemeris',
    ),
  },
  // the size baseline for the ephemeris (Fox, 2026-12-14): main's ephemeris plus its opt-in
  // `celestine/precise` small bodies, which the rewrite's ephemeris includes at better accuracy
  {
    name: 'ephemeris vs main ephemeris + precise (whole)',
    main: "export * from './node_modules/celestine-main/dist/ephemeris/index.js';\nexport { PRECISE_RANGE, getChironPosition as preciseChiron, getCeresPosition as preciseCeres, getPallasPosition as precisePallas, getJunoPosition as preciseJuno, getVestaPosition as preciseVesta } from './node_modules/celestine-main/dist/precise/index.js';",
    rewrite: "export * from './ocaml/js/dist/ephemeris.js';",
  },
];
