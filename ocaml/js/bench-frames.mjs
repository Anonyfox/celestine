// Pass the previous dist/ephemeris.js for an interleaved comparison.
import assert from 'node:assert/strict';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { equatorialVector } from 'celestine/ephemeris';

const runs = [['current', equatorialVector]];
if (process.argv[2]) {
  const previous = await import(pathToFileURL(resolve(process.argv[2])));
  runs.unshift(['previous', previous.equatorialVector]);
}
const positions = Array.from({ length: 1024 }, (_, i) => ({
  longitude: i * 0.35, latitude: i % 101 - 50, distance: 1 + i * 0.002,
  longitudeSpeed: 0, isRetrograde: false,
}));
function sample(fn) {
  const count = 1048576;
  let sum = 0;
  const start = performance.now();
  for (let i = 0; i < count; i++) {
    const j = i & 1023;
    const v = fn(20 + j * 0.01, positions[j]);
    sum += v.x + v.y + v.z;
  }
  return [(performance.now() - start) * 1e6 / count, sum];
}
const times = runs.map(() => []);
for (let round = -2; round < 12; round++) {
  let checksum;
  for (let i = 0; i < runs.length; i++) {
    const k = round % 2 ? runs.length - 1 - i : i;
    const [elapsed, sum] = sample(runs[k][1]);
    assert.ok(Number.isFinite(sum));
    if (checksum !== undefined) assert.equal(sum, checksum);
    checksum = sum;
    if (round >= 0) times[k].push(elapsed);
  }
}
runs.forEach(([label], k) => {
  const xs = times[k].sort((a, b) => a - b);
  console.log(process.version, label, ((xs[5] + xs[6]) / 2).toFixed(2), 'ns/vector');
});
