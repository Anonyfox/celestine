// Module 12: charts, transits, progressions. Each call computes from scratch (a progression
// includes building the natal chart, which main's call does internally too).
import { pairs } from './_helpers.mjs';

const births = (rand, n = 256) =>
  Array.from({ length: n }, () => ({
    year: 1900 + Math.floor(rand() * 120),
    month: 1 + Math.floor(rand() * 12),
    day: 1 + Math.floor(rand() * 28),
    hour: Math.floor(rand() * 24),
    minute: Math.floor(rand() * 60),
    second: 0,
    timezone: Math.round(rand() * 24 - 12),
    latitude: rand() * 120 - 60,
    longitude: rand() * 360 - 180,
  }));
const T0 = 2433282.5; // 1950
const start = (r) => T0 + r() * 27000;
// natal points both builds read: main's NatalPoint { name, longitude, type }, ours { name, longitude, kind }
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
  'ASC',
  'MC',
];
const natal = (r) =>
  NAMES.map((name) => {
    const angle = name === 'ASC' || name === 'MC';
    return {
      name: angle ? (name === 'ASC' ? 'Ascendant' : 'Midheaven') : name,
      longitude: r() * 360,
      type: angle ? 'angle' : name === 'Sun' || name === 'Moon' ? 'luminary' : 'planet',
      kind: angle ? 'angle' : undefined,
    };
  });
const few = (rand, f, n = 64) => Array.from({ length: n }, () => f(rand));

export const workloads = [
  {
    name: 'chart.calculateChart (defaults: 15 bodies, nodes, Lilith, lots, aspects, patterns)',
    inputs: (rand) => births(rand),
    main: (m) => (b) => m.chart.calculateChart(b),
    rewrite: (d) => (b) => d.chart.calculateChart(b),
  },
  {
    name: 'chart.calculateChart (koch, true equinox / main: koch)',
    inputs: (rand) => births(rand),
    main: (m) => (b) => m.chart.calculateChart(b, { houseSystem: 'koch' }),
    rewrite: (d) => (b) =>
      d.chart.calculateChart(b, { houseSystem: 'koch', includeNutation: true }),
  },
  {
    name: 'transits.calculateTransits / getTransits (9 bodies × 12 natal points)',
    inputs: (rand) => few(rand, (r) => ({ jd: start(r), natal: natal(r) }), 256),
    main: (m) => (x) => m.transits.calculateTransits(x.natal, x.jd),
    rewrite: (d) => (x) => d.transits.getTransits(x.natal, x.jd),
  },
  {
    name: 'events.searchTransitPasses / searchTransits (Sun, Mars, Saturn × 12 points, 60 days)',
    inputs: (rand) => few(rand, (r) => ({ jd: start(r), natal: natal(r) }), 16),
    main: (m) => (x) =>
      m.events.searchTransitPasses({
        startJD: x.jd,
        endJD: x.jd + 60,
        natalPoints: x.natal,
        config: { transitingBodies: ['Sun', 'Mars', 'Saturn'] },
      }),
    rewrite: (d) => (x) =>
      d.transits.searchTransits(x.natal, x.jd, x.jd + 60, { bodies: ['Sun', 'Mars', 'Saturn'] }),
  },
  {
    name: 'transits.calculateAllIngresses / findHouseIngresses (Mars, 1 year)',
    inputs: (rand) =>
      few(rand, (r) => {
        const a = r() * 360;
        return {
          jd: start(r),
          cusps: Array.from({ length: 12 }, (_, i) => (a + i * 30 + (r() - 0.5) * 10 + 360) % 360),
        };
      }),
    main: (m) => (x) => m.transits.calculateAllIngresses('Mars', x.cusps, x.jd, x.jd + 365),
    rewrite: (d) => (x) => d.transits.findHouseIngresses('Mars', x.cusps, x.jd, x.jd + 365),
  },
  {
    name: 'transits.findRetrogradePeriods + getRetrogradeShadow (Mercury, 1 year)',
    inputs: (rand) => few(rand, start),
    main: (m) => (jd) =>
      m.transits
        .findRetrogradePeriods('Mercury', jd, jd + 365)
        .map((p) => m.transits.getRetrogradeShadow(p)),
    rewrite: (d) => (jd) => d.transits.findRetrogradePeriods('Mercury', jd, jd + 365),
  },
  {
    name: 'retrograde.getRetrogradeProgress / transits.getRetrogradeProgress (Mars)',
    inputs: (rand) => few(rand, start),
    main: (m) => (jd) => m.retrograde.getRetrogradeProgress('Mars', jd),
    rewrite: (d) => (jd) => d.transits.getRetrogradeProgress('Mars', jd),
  },
  {
    name: 'progressions.calculateProgression (secondary, natal chart included)',
    inputs: (rand) => births(rand, 128).map((b) => ({ b, years: 5 + rand() * 60 })),
    main: (m) => (x) => {
      const y = x.b.year + Math.floor(x.years);
      return m.progressions.calculateProgression(x.b, {
        year: Math.min(y, 2199),
        month: x.b.month,
        day: x.b.day,
      });
    },
    rewrite: (d) => (x) => {
      const c = d.chart.calculateChart(x.b);
      return d.progressions.calculateProgression(c, c.jd + Math.floor(x.years) * 365.2422);
    },
  },
];

// whole subpaths (the rewrite's transits also holds main's celestine/retrograde)
const whole = (name, mains, entry) => ({
  name,
  main: mains.map((m) => `export * from './node_modules/celestine-main/dist/${m}';`).join('\n'),
  rewrite: `export * from './ocaml/js/dist/${entry}.js';`,
});
export const sizes = [
  { name: 'chart: shared surface', ...pairs('calculateChart', 'chart/index.js', 'chart') },
  whole('chart: whole subpath', ['chart/index.js'], 'chart'),
  whole(
    'transits (+ main retrograde): whole subpath',
    ['transits/index.js', 'retrograde/index.js'],
    'transits',
  ),
  whole('progressions: whole subpath', ['progressions/index.js'], 'progressions'),
];
