// Run after building the rewrite. The argument is a saved earlier JS dist directory.
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import * as next from 'celestine/ephemeris';
import * as currentProgressions from 'celestine/progressions';
const dir = process.argv[2];
if (!dir) throw Error('Pass the previous rewrite dist directory as an argument');
const previous = (name) => import(pathToFileURL(resolve(dir, name + '.js')));
const old = await previous('ephemeris'),
  previousProgressions = await previous('progressions');
let n = 0,
  lon = 0,
  lat = 0,
  speed = 0,
  dist = 0,
  retrogradeChanges = 0;
for (const t of [
  2378496.99999,
  2378497,
  2524594,
  2524594.00001,
  ...Array.from({ length: 256 }, (_, i) => 2378497 + (i * 146097) / 255),
])
  for (const nut of [true, false]) {
    const reference = old.getAllPositions(t, Object.values(old.CelestialBody), { includeNutation: nut });
    for (const [k, p] of next.getAllPositions(t, Object.values(next.CelestialBody), {
      includeNutation: nut,
    })) {
      const q = reference.get(k);
      const d = Math.abs(p.longitude - q.longitude);
      lon = Math.max(lon, Math.min(d, 360 - d) * 3600);
      lat = Math.max(lat, 3600 * Math.abs(p.latitude - q.latitude));
      speed = Math.max(speed, 3600 * Math.abs(p.longitudeSpeed - q.longitudeSpeed));
      dist = Math.max(dist, Math.abs(p.distance - q.distance));
      if (p.isRetrograde !== q.isRetrograde) retrogradeChanges++;
      n++;
    }
  }
if (![lon, lat, speed, dist].every(Number.isFinite) || n !== 10920)
  throw Error('Incomplete or non-finite comparison');
console.log({
  positions: n,
  longitudeArcsec: lon,
  latitudeArcsec: lat,
  speedArcsecPerDay: speed,
  distanceAU: dist,
  retrogradeChanges,
});

const checksum = (x) =>
  x.longitude + x.latitude + x.distance + x.longitudeSpeed + Number(x.isRetrograde);
const bodies = old.DEFAULT_BODIES.slice(0, 10),
  jds = Array.from({ length: 64 }, (_, i) => 2415020 + 511.37 * i);
for (const mode of ['ten', 'solarArc', 'mercury', 'tenNoSpeed']) {
  const f = [old, next].map((e, k) => (i) => {
    const t = jds[i & 63];
    if (mode === 'solarArc')
      return (k ? currentProgressions : previousProgressions)
        .progressedAspects('SolarArc', 2451545, t, bodies)
        .reduce((s, x) => s + x.deviation, 0);
    if (mode === 'mercury') return checksum(e.getMercuryPosition(t));
    let s = 0;
    for (const x of e.getAllPositions(t, bodies, { includeSpeed: mode !== 'tenNoSpeed' }).values())
      s += checksum(x);
    return s;
  });
  const xs = [[], []];
  const n = 512,
    checks = [];
  for (let r = 0; r < 17; r++)
    for (const k of r % 2 ? [1, 0] : [0, 1]) {
      let s = 0,
        t = performance.now();
      for (let i = 0; i < n; i++) s += f[k](i);
      checks[k] = s;
      if (r) xs[k].push(((performance.now() - t) * 1e3) / n);
    }
  if (!checks.every(Number.isFinite) || Math.abs(checks[0] - checks[1]) / n > 1e-4) throw Error('checksum ' + mode);
  console.log(
    process.version,
    mode,
    'previous/current µs',
    ...xs.map((x) => {
      x.sort((a, b) => a - b);
      return ((x[7] + x[8]) / 2).toFixed(3);
    }),
  );
}
