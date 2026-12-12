// Run after the package build. Pass a saved dist directory for an interleaved comparison.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import * as current from 'celestine/time';

const bytes = readFileSync(new URL('../test/zoneinfo/Europe/Berlin', import.meta.url));
const before = process.argv[2];
const apis = before
  ? [await import(pathToFileURL(resolve(before, 'time.js')).href), current]
  : [current];
console.log(process.version, 'µs per operation,', before ? 'previous and current' : 'current');
for (const workload of ['decode', 'lookup']) {
  const calls = apis.map(({ zoneFromTZif }) => {
    const at = zoneFromTZif(bytes);
    return workload === 'decode'
      ? () => zoneFromTZif(bytes)(1000000000)
      : (i) => at(1736200000 + i);
  });
  const samples = calls.map(() => []);
  const batch = (fn, n) => {
    let sum = 0;
    const start = performance.now();
    for (let i = 0; i < n; ++i) sum += fn(i);
    return [performance.now() - start, sum];
  };
  let n = 1;
  while (Math.min(...calls.map((f) => batch(f, n)[0])) < 20) n *= 2;
  for (let round = 0; round < 12; ++round) {
    const order = Array.from(calls.keys());
    if (round % 2) order.reverse();
    let expected;
    for (const k of order) {
      const [elapsed, sum] = batch(calls[k], n);
      if (expected !== undefined) assert.equal(sum, expected);
      expected = sum;
      samples[k].push((elapsed * 1000) / n);
    }
  }
  console.log(workload, ...samples.map((xs) => {
    xs.sort((a, b) => a - b);
    return ((xs[5] + xs[6]) / 2).toFixed(3);
  }));
}
