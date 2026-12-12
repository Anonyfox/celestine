import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { createInterface } from 'node:readline';
import { join, resolve } from 'node:path';
import * as E from 'celestine/events';
import { withMainBuild } from './main-build.mjs';
const birth = 2451545,
  longitude = 18,
  latitude = 78;
const keys = ['solar', 'meridian', 'polar', 'aspect'];
// Optional third and fourth arguments compare a saved dist and its release
// worker in the same trials. The native clocks exclude IPC.
const previous = process.argv[3] && (await import(join(resolve(process.argv[3]), 'events.js')));
const workers = [process.argv[2], ...(previous ? [process.argv[4]] : [])].map((path) => {
  const proc = spawn(resolve(path));
  return { proc, reader: createInterface({ input: proc.stdout })[Symbol.asyncIterator]() };
});
const principal = (x) => ((x + 540) % 360) - 180;
function mainSearch(angles, sun, key) {
  const solar = key === 'solar',
    axis = key === 'meridian' ? 'midheaven' : 'ascendant';
  const levels = key === 'aspect' ? [150, 180] : Array.from({ length: 12 }, (_, i) => 30 * i);
  const natal = angles(birth)[axis];
  const sun0 = solar ? sun(birth) : 0;
  const at = (t) => (solar ? natal + principal(sun(t) - sun0) : angles(t)[axis]);
  const days = solar ? 85 : 1.05;
  const steps = Math.ceil(days * (solar ? 0.25 : 48));
  let a = birth,
    x = at(a);
  const hits = [];
  for (let i = 1; i <= steps; i++) {
    const b = birth + (days * i) / steps,
      y = at(b),
      delta = principal(y - x);
    for (const level of levels) {
      const left = principal(x - level);
      if (left * (left + delta) > 0 || !delta) continue;
      let lo = a,
        hi = b,
        flo = left,
        fhi = left + delta,
        hit;
      while (true) {
        const secant = lo - (flo * (hi - lo)) / (fhi - flo);
        if (secant === lo || secant === hi) {
          hit = secant;
          break;
        }
        const mid = secant > lo && secant < hi ? secant : (lo + hi) / 2;
        if (mid === lo || mid === hi) {
          hit = mid;
          break;
        }
        const f = principal(at(mid) - level);
        if (f === 0) {
          hit = mid;
          break;
        }
        if (f < 0 === flo < 0) {
          lo = mid;
          flo = f;
        } else {
          hi = mid;
          fhi = f;
        }
      }
      hits.push(birth + (hit - birth) * 365.25);
    }
    a = b;
    x = y;
  }
  return hits.sort((x, y) => x - y);
}
try {
  await withMainBuild(async (dir, sha) => {
    const time = await import(join(dir, 'dist/time/index.js')),
      houses = await import(join(dir, 'dist/houses/index.js'));
    const angles = (t) =>
      houses.calculateAngles(
        time.localSiderealTime(time.greenwichMeanSiderealTime(t), longitude),
        houses.obliquityOfEcliptic(time.toTT(t)),
        latitude,
      );
    const e = await import(join(dir, 'dist/ephemeris/index.js'));
    const sun = (t) => e.getSunPosition(time.toTT(t), { includeSpeed: false }).longitude;
    console.log(process.version, sha);
    for (const key of keys) {
      const q = {
        axis: key === 'meridian' ? 'midheaven' : 'ascendant',
        angleMethod: key === 'solar' ? 'solar-arc' : 'symbolic-time',
        latitude,
        longitude,
        natalLongitude: 165,
        aspect: 15,
      };
      const interval = { start: birth, end: birth + 365.25 * (key === 'solar' ? 85 : 1.05) };
      const run = (api) => {
        const lookup =
          key === 'aspect' ? api.findProgressedAngleAspectTimes : api.findProgressedAngleIngresses;
        return lookup('Secondary', birth, q, interval).map((h) => h.targetUT);
      };
      const fns = [
        () => mainSearch(angles, sun, key),
        () => run(E),
        ...(previous ? [() => run(previous)] : []),
      ];
      const reference = run(E);
      const sums = [reference, ...(previous ? [run(previous)] : [])].map((rows) =>
        rows.reduce((s, t) => s + t - birth, 0),
      );
      const control = fns[0]();
      assert.equal(control.length, reference.length);
      control.forEach((v, i) =>
        assert.ok(
          Math.abs(v - reference[i]) < (key === 'solar' ? 0.1 : 0.001),
          key + ' main control epoch',
        ),
      );
      const width = fns.length + workers.length;
      const counts = Array(width).fill(1),
        times = Array.from({ length: width }, () => []);
      async function trial(k, n) {
        if (k >= fns.length) {
          const i = k - fns.length,
            { proc, reader } = workers[i];
          proc.stdin.write(key + ' ' + n + '\n');
          const [ms, count, checksum] = (await reader.next()).value.split(' ').map(Number);
          assert.equal(count, n * reference.length);
          assert.ok(Math.abs(checksum / n - sums[i]) < 0.001);
          return ms;
        }
        let count = 0;
        const t = performance.now();
        for (let i = 0; i < n; i++) count += fns[k]().length;
        const elapsed = performance.now() - t;
        assert.equal(count, n * reference.length);
        return elapsed;
      }
      for (let k = 0; k < width; k++) while ((await trial(k, counts[k])) < 12) counts[k] *= 2;
      for (let round = 0; round < 7; round++)
        for (let lane = 0; lane < width; lane++) {
          const k = (round + lane) % width;
          times[k].push(((await trial(k, counts[k])) * 1000) / counts[k]);
        }
      console.log(
        key,
        reference.length,
        ...times.map((a) => a.sort((x, y) => x - y)[3].toFixed(2)),
      );
    }
  });
} finally {
  for (const { proc } of workers) proc.stdin.end();
}
