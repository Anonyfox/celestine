import { many, pairs } from './_helpers.mjs';

const PLANETS = [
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
];

export const workloads = [
  {
    name: 'zodiac.eclipticToZodiac',
    inputs: (rand) => many(rand, (r) => r() * 360),
    main: (m) => m.zodiac.eclipticToZodiac,
    rewrite: (d) => d.zodiac.eclipticToZodiac,
  },
  {
    name: 'zodiac.eclipticToZodiac (any real, −720…1080)',
    inputs: (rand) => many(rand, (r) => r() * 1800 - 720),
    main: (m) => m.zodiac.eclipticToZodiac,
    rewrite: (d) => d.zodiac.eclipticToZodiac,
  },
  {
    name: 'zodiac.formatZodiacPosition',
    inputs: (rand) =>
      many(rand, (r) => [
        {
          degreeInSign: r() * 30,
          degree: Math.floor(r() * 30),
          minute: Math.floor(r() * 60),
          second: Math.floor(r() * 60),
          sign: Math.floor(r() * 12),
          signName: 'Leo',
        },
        { includeSeconds: r() < 0.5, useSymbol: r() < 0.5, decimalDegrees: r() < 0.3 },
      ]),
    main: (m) => {
      const f = m.zodiac.formatZodiacPosition;
      return (x) => f(x[0], x[1]);
    },
    rewrite: (d) => {
      const f = d.zodiac.formatZodiacPosition;
      return (x) => f(x[0], x[1]);
    },
  },
  {
    name: 'zodiac.getPlanetaryDignity',
    inputs: (rand) =>
      many(rand, (r) => [PLANETS[Math.floor(r() * 10)], Math.floor(r() * 12), r() * 30]),
    main: (m) => {
      const f = m.zodiac.getPlanetaryDignity;
      return (x) => f(x[0], x[1], x[2]);
    },
    rewrite: (d) => {
      const f = d.zodiac.getPlanetaryDignity;
      return (x) => f(x[0], x[1], x[2]);
    },
  },
];

export const sizes = [
  { name: 'zodiac: eclipticToZodiac', ...pairs('eclipticToZodiac', 'zodiac/index.js', 'zodiac') },
  {
    name: 'zodiac: getPlanetaryDignity',
    ...pairs('getPlanetaryDignity', 'zodiac/index.js', 'zodiac'),
  },
  {
    name: 'zodiac: shared surface',
    ...pairs(
      'eclipticToZodiac, formatZodiacPosition, getSignInfo, getSignName, getSignSymbol, getPlanetaryDignity, isRuler, isExalted, isDetriment, isFall, SIGN_DATA, PLANETARY_RULERSHIPS, EXALTATIONS, PLANET_SYMBOLS, DIGNITY_STRENGTH, Sign, Element, Modality, Polarity, Planet, DignityState',
      'zodiac/index.js',
      'zodiac',
    ),
  },
];
