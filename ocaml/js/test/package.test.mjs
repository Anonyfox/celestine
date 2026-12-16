// The published package as a consumer sees it (REWRITE.md module 13): `node build.mjs --package`
// into a temporary directory installed as `celestine`, then ESM and CJS agree, the consumer
// contract of AGENTS.md holds, TypeScript resolves the types in both module systems, and a bundler
// keeps only what is imported from the root.
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, rmSync, symlinkSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { after, before, test } from 'node:test';
import { pathToFileURL } from 'node:url';
import { build } from 'esbuild';
import { gzipSync } from 'fflate';

const here = resolve(import.meta.dirname, '..');
const repo = resolve(here, '../..');
let dir, pkg, esm, cjs;

before(async () => {
  dir = mkdtempSync(join(tmpdir(), 'celestine-package-'));
  pkg = join(dir, 'node_modules', 'celestine');
  mkdirSync(pkg, { recursive: true });
  execFileSync(process.execPath, [join(here, 'build.mjs'), '--package', pkg], { stdio: 'ignore' });
  writeFileSync(
    join(pkg, 'package.json'),
    JSON.stringify({
      name: 'celestine',
      type: 'module',
      sideEffects: false,
      exports: {
        '.': {
          import: { types: './dist/index.d.ts', default: './dist/index.js' },
          require: { types: './dist/index.d.cts', default: './dist/index.cjs' },
        },
      },
    }),
  );
  symlinkSync(join(repo, 'node_modules', 'typescript'), join(dir, 'node_modules', 'typescript'));
  esm = await import(pathToFileURL(join(pkg, 'dist/index.js')).href);
  cjs = createRequire(join(dir, 'x.js'))('celestine');
});
after(() => rmSync(dir, { recursive: true, force: true }));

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

test('ESM and CJS export the same names and values', () => {
  assert.deepEqual(Object.keys(esm).sort(), Object.keys(cjs).sort());
  assert.deepEqual(esm.calculateChart(birth), cjs.calculateChart(birth));
  assert.deepEqual(esm.findSeasons(2461041.5, 2461406.5), cjs.findSeasons(2461041.5, 2461406.5));
  // a namespace and the flat name are the same function
  assert.equal(esm.ephemeris.getMercuryPosition, esm.getMercuryPosition);
  assert.equal(esm.transits.searchTransits, esm.searchTransits);
});

test('consumer contract (AGENTS.md)', () => {
  for (const api of [esm, cjs]) {
    for (const ns of ['time', 'zodiac', 'ephemeris', 'transits', 'aspects', 'chart'])
      assert.equal(typeof api[ns], 'object', ns);
    assert.equal(api.toJulianDate(birth), 2451545);
    assert.equal(api.time.toJulianDate({ ...birth, hour: 84 }), 2451548);
    const d = api.time.fromJulianDate(2451545);
    assert.deepEqual(Object.keys(d).sort(), ['day', 'hour', 'minute', 'month', 'second', 'year']);
    const z = api.zodiac.eclipticToZodiac(123.456);
    for (const k of [
      'sign',
      'signName',
      'longitude',
      'degreeInSign',
      'degree',
      'minute',
      'second',
      'formatted',
    ])
      assert.ok(k in z, k);
    assert.match(z.formatted, /^\d+°\d\d'\d\d" Leo$/);
    for (const n of [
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
      'Chiron',
      'Ceres',
      'Pallas',
      'Juno',
      'Vesta',
    ]) {
      const f = api.ephemeris[`get${n}Position`];
      const p = [2451545].map(f)[0]; // callable as a bare reference with one argument
      assert.ok(
        p.longitude >= 0 &&
          p.longitude < 360 &&
          typeof p.longitudeSpeed === 'number' &&
          p.isRetrograde === p.longitudeSpeed < 0,
        n,
      );
    }
    const nn = api.ephemeris.getNorthNode(2451545);
    for (const k of ['northNode', 'southNode', 'speed', 'isRetrograde']) assert.ok(k in nn, k);
    const ml = api.ephemeris.getMeanLilith(2451545);
    for (const k of ['longitude', 'speed', 'isRetrograde']) assert.ok(k in ml, k);
    const st = api.transits.findStationPoints(api.CelestialBody.Mercury, 2451545, 2451725);
    assert.ok(
      st.length >= 2 &&
        st.every(
          (s) =>
            (s.type === 'station-retrograde' || s.type === 'station-direct') &&
            typeof s.jd === 'number' &&
            typeof s.longitude === 'number',
        ),
    );
    assert.deepEqual(
      api.transits.findStationPoints(api.CelestialBody.Mercury, 2451545, 2451546),
      [],
    );
    assert.equal(
      typeof api.transits.estimateNextAspect(api.CelestialBody.Saturn, 0, 90, 2451545),
      'number',
    );
    const bodies = [
      { name: 'a', longitude: 0 },
      { name: 'b', longitude: 120 },
      { name: 'c', longitude: 240 },
    ];
    const asp = api.aspects.findAllAspects(bodies, {
      aspectTypes: [api.aspects.AspectType.Trine],
      orbs: { trine: 8 },
    });
    assert.equal(asp.length, 3);
    assert.ok(Array.isArray(api.aspects.calculateAspects(bodies).aspects));
    assert.deepEqual(api.aspects.detectGrandTrine(asp)[0].bodies.slice().sort(), ['a', 'b', 'c']);
    assert.ok(
      Array.isArray(api.aspects.detectTSquare(asp)) &&
        Array.isArray(api.aspects.detectGrandCross(asp)),
    );
    assert.equal(typeof api.aspects.findPatterns, 'function');
    assert.deepEqual(
      ['Conjunction', 'Trine', 'Square', 'Opposition'].map((k) => api.aspects.AspectType[k]),
      ['conjunction', 'trine', 'square', 'opposition'],
    );
    const c = api.chart.calculateChart(birth, { houseSystem: 'placidus' });
    assert.deepEqual(
      c.planets.slice(0, 5).map((p) => p.name),
      ['Sun', 'Moon', 'Mercury', 'Venus', 'Mars'],
    );
    for (const p of c.planets)
      for (const k of ['signName', 'degree', 'formatted', 'isRetrograde']) assert.ok(k in p, k);
    for (const k of ['signName', 'degree', 'formatted']) assert.ok(k in c.angles.ascendant, k);
    assert.ok(!c.planets.some((p) => /Node/.test(p.name)));
    assert.deepEqual(Object.values(api.CelestialBody).slice(0, 10), [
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
    ]);
  }
});

test('TypeScript resolves the types for ESM and CJS consumers', () => {
  const tsc = join(repo, 'node_modules/typescript/bin/tsc');
  writeFileSync(
    join(dir, 'esm.mts'),
    `import { calculateChart, searchTransits, ephemeris, type Chart } from 'celestine';
const c: Chart = calculateChart({ year: 1990, month: 6, day: 15, hour: 14, timezone: 'Europe/Berlin', latitude: 52.5, longitude: 13.4 });
const p: number = ephemeris.getMercuryPosition(c.jd).longitude;
void [searchTransits(c, c.jd, c.jd + 30), p];
`,
  );
  writeFileSync(
    join(dir, 'cjs.cts'),
    `import celestine = require('celestine');
const c = celestine.calculateChart({ year: 1990, month: 6, day: 15, hour: 14, timezone: 2, latitude: 52.5, longitude: 13.4 });
const s: string = c.angles.ascendant.signName;
void s;
`,
  );
  try {
    execFileSync(
      process.execPath,
      [
        tsc,
        '--noEmit',
        '--strict',
        '--module',
        'nodenext',
        '--moduleResolution',
        'nodenext',
        '--target',
        'es2022',
        '--skipLibCheck',
        'false',
        'esm.mts',
        'cjs.cts',
      ],
      { cwd: dir, stdio: 'pipe' },
    );
  } catch (e) {
    assert.fail(e.stdout.toString());
  }
});

test('a bundler keeps only what is imported from the root', async () => {
  const size = async (contents) => {
    const r = await build({
      stdin: { contents, resolveDir: dir },
      bundle: true,
      minify: true,
      format: 'esm',
      platform: 'neutral',
      treeShaking: true,
      write: false,
      logLevel: 'silent',
    });
    return gzipSync(r.outputFiles[0].contents, { level: 9, mtime: 0 }).length;
  };
  const full = await size(`export * from 'celestine';`);
  const jd = await size(`export { toJulianDate } from 'celestine';`);
  const z = await size(`export { eclipticToZodiac } from 'celestine';`);
  const houses = await size(`export { placidusHouses } from 'celestine';`);
  assert.ok(jd < 1024, `toJulianDate ${jd} B`);
  assert.ok(z < 2048, `eclipticToZodiac ${z} B`);
  assert.ok(houses < 4096, `placidusHouses ${houses} B`);
  assert.ok(full > 40 * jd);
});

test('the root is generated from the modules (gen-root.mjs is up to date)', async () => {
  const { readFileSync } = await import('node:fs');
  const before = ['index.mjs', 'index.d.ts'].map((f) => readFileSync(join(here, 'src', f), 'utf8'));
  execFileSync(process.execPath, [join(here, 'gen-root.mjs')], { stdio: 'ignore' });
  const now = ['index.mjs', 'index.d.ts'].map((f) => readFileSync(join(here, 'src', f), 'utf8'));
  assert.deepEqual(now, before, 'run `node ocaml/js/gen-root.mjs` and commit the root');
});
