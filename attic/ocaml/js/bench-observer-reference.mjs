// Fixed-cadence comparison for ordinary crossings at the benchmark site.
// It does not implement grazing events, polar classification, or endpoint ownership.
import { readFile } from 'node:fs/promises';
import { join } from 'node:path';
import { build } from 'esbuild';

export async function mainSky(directory) {
  // Main has no public observer search. Expose its actual eclipse geometry
  // only in this in-memory measurement bundle; the archived source is untouched.
  const path = join(directory, 'src/events');
  const source = await readFile(join(path, 'eclipse-local.ts'), 'utf8');
  const result = await build({
    stdin: { contents: source + '\nexport { sky as benchmarkSky };', resolveDir: path, loader: 'ts' },
    bundle: true, platform: 'node', format: 'esm', write: false, logLevel: 'silent',
  });
  const { benchmarkSky } = await import('data:text/javascript;base64,' + Buffer.from(result.outputFiles[0].contents).toString('base64'));
  return (body, tt, site) => {
    const pair = benchmarkSky(tt, site);
    const p = body === 'Sun' ? pair.sun : pair.moon;
    return { altitude: p.altitude, azimuth: p.azimuth, distance: p.distance * (6378.137 / 149597870.7) };
  };
}

export function referenceEvents(observe, body, site, start, stop, horizon, samplesPerDay = 12) {
  const rad = Math.PI / 180;
  function value(t) {
    const p = observe(body, t, site);
    if (typeof horizon === 'number') return p.altitude - horizon;
    if (horizon === 'meridian') return Math.sin(p.azimuth * rad);
    if (horizon === 'civil') return p.altitude + 6;
    const radius = horizon === 'sunrise' ? 695700 : 1737.4;
    return p.altitude + 34 / 60 + Math.asin(radius / (149597870.7 * p.distance)) / rad;
  }
  const times = [];
  let a = start, fa = value(a);
  for (let k = 1; a < stop; k++) {
    const b = Math.min(stop, start + k / samplesPerDay);
    const fb = value(b);
    if ((fa < 0) !== (fb < 0)) {
      let left = a, right = b, l = fa, r = fb;
      // Refine to better than 0.02 s, with a bisection fallback for flat residuals.
      for (let i = 0; i < 32 && right - left > 2e-7; i++) {
        const secant = left - l * (right - left) / (r - l);
        const tt = secant <= left || secant >= right || i % 4 === 3 ? (left + right) / 2 : secant;
        const f = value(tt);
        if (f === 0) { left = right = tt; break; }
        if ((f < 0) === (l < 0)) { left = tt; l = f; } else { right = tt; r = f; }
      }
      times.push(Math.abs(l) < Math.abs(r) ? left : right);
    }
    a = b;
    fa = fb;
  }
  return times;
}
