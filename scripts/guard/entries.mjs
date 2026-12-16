// Every entry imports from the package root, as a consumer does. Flat names tree-shake in every
// bundler; namespace member access (ephemeris.getSunPosition) does not in esbuild, so the
// namespace form of the realistic consumer is measured too.
const ten = [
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
export const realistic = `import {toJulianDate, fromJulianDate, eclipticToZodiac, calculateChart, findStationPoints, findAllAspects, ${ten.map((n) => `get${n}Position`).join(', ')}} from 'celestine';
export {toJulianDate, fromJulianDate, eclipticToZodiac, calculateChart, findStationPoints, findAllAspects};
export const positions = [${ten.map((n) => `get${n}Position`).join(',')}];`;
export const entries = {
  full: `export * from 'celestine';`,
  toJulianDate: `export {toJulianDate} from 'celestine';`,
  eclipticToZodiac: `export {eclipticToZodiac} from 'celestine';`,
  getSunPosition: `export {getSunPosition} from 'celestine';`,
  getMercuryPosition: `export {getMercuryPosition} from 'celestine';`,
  getChironPosition: `export {getChironPosition} from 'celestine';`,
  getAllPositions: `export {getAllPositions} from 'celestine';`,
  calculateChart: `export {calculateChart} from 'celestine';`,
  realistic,
  'realistic.namespaces': `import {toJulianDate, time, eclipticToZodiac, ephemeris, transits, aspects, calculateChart} from 'celestine';
export {toJulianDate, eclipticToZodiac, calculateChart};
export const fromJulianDate = time.fromJulianDate;
export const positions = [${ten.map((n) => `ephemeris.get${n}Position`).join(',')}];
export const findStationPoints = transits.findStationPoints;
export const findAllAspects = aspects.findAllAspects;`,
  events: `import {events} from 'celestine'; export default events;`,
  findSeasons: `export {findSeasons} from 'celestine';`,
  findLunarPhases: `export {findLunarPhases} from 'celestine';`,
  findStations: `export {findStations} from 'celestine';`,
  getRetrogradeProgress: `export {getRetrogradeProgress} from 'celestine';`,
  searchTransits: `export {searchTransits} from 'celestine';`,
  calculateProgression: `export {calculateProgression} from 'celestine';`,
};
export const bundleOptions = {
  bundle: true,
  minify: true,
  format: 'esm',
  platform: 'neutral',
  treeShaking: true,
  write: false,
  logOverride: { 'duplicate-case': 'silent' },
};
