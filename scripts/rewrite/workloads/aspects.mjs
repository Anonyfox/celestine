import { many, pairs } from './_helpers.mjs';

const NAMES = [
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
const SPEEDS = [1, 13.2, 1.2, 1.1, 0.6, 0.08, 0.03, 0.01, 0.006, 0.004];
const ALL = [
  'conjunction',
  'sextile',
  'square',
  'trine',
  'opposition',
  'semi-sextile',
  'semi-square',
  'quintile',
  'sesquiquadrate',
  'biquintile',
  'quincunx',
  'septile',
  'novile',
  'decile',
];

// A ten-body chart with speeds (retrograde about a fifth of the time for the planets).
const chart = (r) =>
  NAMES.map((name, i) => ({
    name,
    longitude: r() * 360,
    longitudeSpeed: SPEEDS[i] * (i > 1 && r() < 0.2 ? -0.5 : 1) * (0.8 + 0.4 * r()),
  }));

// Aspect lists of a wide-orb twelve-body chart, as calculateChart passes them to the detectors
// (each aspect refers to its bodies' name strings, as findAllAspects' output does).
const P = Array.from({ length: 12 }, (_, i) => `P${i}`);
const aspectList = (r) => {
  const types = ['conjunction', 'sextile', 'square', 'trine', 'opposition', 'quincunx'];
  const angle = [0, 60, 90, 120, 180, 150];
  const orb = [12, 8, 10, 10, 12, 5];
  const lon = Array.from({ length: 12 }, () => r() * 360);
  const out = [];
  for (let i = 0; i < 12; i++)
    for (let j = i + 1; j < 12; j++) {
      let d = Math.abs(lon[i] - lon[j]);
      if (d > 180) d = 360 - d;
      for (let t = 0; t < 6; t++)
        if (Math.abs(d - angle[t]) <= orb[t]) {
          out.push({
            body1: P[i],
            body2: P[j],
            type: types[t],
            angle: angle[t],
            separation: d,
            deviation: Math.abs(d - angle[t]),
            orb: orb[t],
            strength: 50,
            isApplying: null,
            isOutOfSign: false,
            symbol: '',
          });
          break;
        }
    }
  return out;
};

const ALL_CONFIG = { aspectTypes: ALL, orbs: { conjunction: 10, opposition: 10, septile: 1.5 } };

export const workloads = [
  {
    name: 'aspects.angularSeparation',
    inputs: (rand) => many(rand, (r) => [r() * 720 - 180, r() * 720 - 180]),
    main: (m) => {
      const f = m.aspects.angularSeparation;
      return (x) => f(x[0], x[1]);
    },
    rewrite: (d) => {
      const f = d.aspects.angularSeparation;
      return (x) => f(x[0], x[1]);
    },
  },
  {
    name: 'aspects.findAllAspects (10 bodies)',
    inputs: (rand) => many(rand, chart),
    main: (m) => {
      const f = m.aspects.findAllAspects;
      return (b) => f(b);
    },
    rewrite: (d) => {
      const f = d.aspects.findAllAspects;
      return (b) => f(b);
    },
  },
  {
    name: 'aspects.findAllAspects (10 bodies, all 14 types, custom orbs)',
    inputs: (rand) => many(rand, chart),
    main: (m) => {
      const f = m.aspects.findAllAspects;
      return (b) => f(b, ALL_CONFIG);
    },
    rewrite: (d) => {
      const f = d.aspects.findAllAspects;
      return (b) => f(b, ALL_CONFIG);
    },
  },
  {
    name: 'aspects.calculateAspects (10 bodies)',
    inputs: (rand) => many(rand, chart),
    main: (m) => {
      const f = m.aspects.calculateAspects;
      return (b) => f(b);
    },
    rewrite: (d) => {
      const f = d.aspects.calculateAspects;
      return (b) => f(b);
    },
  },
  {
    name: 'aspects.findPatterns (12-body wide-orb aspect list)',
    inputs: (rand) => many(rand, aspectList),
    main: (m) => m.aspects.findPatterns,
    rewrite: (d) => d.aspects.findPatterns,
  },
  {
    name: 'aspects.detectGrandTrine + detectTSquare + detectGrandCross',
    inputs: (rand) => many(rand, aspectList),
    main: (m) => {
      const { detectGrandTrine: g, detectTSquare: t, detectGrandCross: c } = m.aspects;
      return (x) => g(x).length + t(x).length + c(x).length;
    },
    rewrite: (d) => {
      const { detectGrandTrine: g, detectTSquare: t, detectGrandCross: c } = d.aspects;
      return (x) => g(x).length + t(x).length + c(x).length;
    },
  },
];

export const sizes = [
  { name: 'aspects: findAllAspects', ...pairs('findAllAspects', 'aspects/index.js', 'aspects') },
  {
    name: 'aspects: calculateAspects + patterns',
    ...pairs(
      'calculateAspects, detectGrandTrine, detectTSquare, detectGrandCross',
      'aspects/index.js',
      'aspects',
    ),
  },
  {
    name: 'aspects: shared surface',
    ...pairs(
      'ALL_ASPECTS, ASPECT_DEFINITIONS, ASPECT_SIGN_SEPARATIONS, AspectType, DEFAULT_ORBS, KEPLER_ASPECTS, MAJOR_ASPECTS, MINOR_ASPECTS, PatternType, anglesAreEqual, angularSeparation, applyOutOfSignPenalty, calculateAspects, calculateStrength, createAspectConfig, detectAspect, detectGrandCross, detectGrandTrine, detectKite, detectMysticRectangle, detectStellium, detectTSquare, detectYod, filterAspectsByBody, filterAspectsByType, findAllAspects, findAllMatchingAspects, findMatchingAspect, findPatterns, formatAspect, formatPattern, getAspectSummary, getOrb, getPatternSummary, getSignIndex, getStrongestAspect, isOutOfSign, isWithinOrb, midpoint, normalizeAngle, signSeparation, signedAngle',
      'aspects/index.js',
      'aspects',
    ),
  },
];
