import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import * as esm from 'celestine';
import { build } from 'esbuild';
import { bundleOptions, entries } from './entries.mjs';

const cjs = createRequire(import.meta.url)('celestine');
const birth = {
  year: 2000,
  month: 1,
  day: 1,
  hour: 12,
  minute: 0,
  second: 0,
  timezone: 0,
  latitude: 51.5,
  longitude: 0,
};
for (const api of [esm, cjs]) {
  assert.equal(api.toJulianDate(birth), 2451545);
  assert.equal(api.time.fromJulianDate(2451545).year, 2000);
  assert.equal(api.eclipticToZodiac(0).signName, 'Aries');
}
for (const name of ['getSunPosition', 'getMoonPosition', 'getMercuryPosition'])
  assert.deepEqual(esm.ephemeris[name](2451545), cjs.ephemeris[name](2451545));
assert.deepEqual(esm.calculateChart(birth), cjs.calculateChart(birth));
for (const name of ['toJulianDate', 'realistic']) {
  const result = await build({
    ...bundleOptions,
    stdin: { contents: entries[name], resolveDir: process.cwd() },
  });
  const api = await import(
    `data:text/javascript;base64,${Buffer.from(result.outputFiles[0].contents).toString('base64')}`
  );
  assert.equal(api.toJulianDate(birth), 2451545);
  if (name === 'realistic') {
    assert.equal(api.fromJulianDate(2451545).year, 2000);
    assert.equal(api.eclipticToZodiac(0).signName, 'Aries');
    for (const [index, body] of [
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
    ].entries())
      assert.deepEqual(api.positions[index](2451545), esm.ephemeris[`get${body}Position`](2451545));
    assert.deepEqual(api.findStationPoints(esm.CelestialBody.Mercury, 2451545, 2451546), []);
    assert.deepEqual(
      api.findAllAspects([
        { name: 'a', longitude: 0 },
        { name: 'b', longitude: 120 },
      ]),
      esm.aspects.findAllAspects([
        { name: 'a', longitude: 0 },
        { name: 'b', longitude: 120 },
      ]),
    );
    assert.deepEqual(api.calculateChart(birth), esm.calculateChart(birth));
  }
}
console.log('Consumer: ESM, CJS, namespaces, named imports and executed package bundles pass.');
// One entry point: every module is a root namespace, and each of its names is also a flat root
// export (the same function), so named imports tree-shake.
for (const name of [
  'ephemeris',
  'time',
  'zodiac',
  'aspects',
  'transits',
  'chart',
  'houses',
  'progressions',
  'events',
]) {
  assert.equal(typeof esm[name], 'object', name);
  assert.deepEqual(Object.keys(esm[name]).sort(), Object.keys(cjs[name]).sort(), name);
  // the flat Planet is ephemeris's (every body); zodiac's dignity planets are a subset
  for (const key of Object.keys(esm[name]))
    if (!(name === 'zodiac' && key === 'Planet'))
      assert.equal(esm[name][key], esm[key], `${name}.${key}`);
}
for (const sub of ['ephemeris', 'events', 'precise', 'retrograde'])
  await assert.rejects(import(`celestine/${sub}`), { code: 'ERR_PACKAGE_PATH_NOT_EXPORTED' });
assert.deepEqual(esm.findSeasons(2461041.5, 2461406.5), cjs.findSeasons(2461041.5, 2461406.5));
assert.deepEqual(esm.getPallasPosition(2460000.5), cjs.getPallasPosition(2460000.5));
assert.deepEqual(
  esm.getRetrogradeProgress(esm.CelestialBody.Mercury, 2460415),
  cjs.getRetrogradeProgress(cjs.CelestialBody.Mercury, 2460415),
);
console.log('Consumer: one root entry; namespaces equal their flat names; no subpaths.');
const manifest = JSON.parse(readFileSync(new URL('../../package.json', import.meta.url), 'utf8'));
const pkgCjs = createRequire(import.meta.url)('celestine/package.json');
const { default: pkgEsm } = await import('celestine/package.json', { with: { type: 'json' } });
assert.equal(pkgCjs.version, manifest.version);
assert.equal(pkgEsm.version, manifest.version);
assert.equal(pkgCjs.name, 'celestine');
console.log(
  `Consumer: celestine/package.json resolves in CJS and ESM (version ${manifest.version}).`,
);
