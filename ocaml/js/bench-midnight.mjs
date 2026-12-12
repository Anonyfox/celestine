// Pass the previous rewrite's dist/time.js. Main accepts IANA names only.
import { pathToFileURL } from 'node:url';
import { resolve } from 'node:path';
import { localDayToUT as current } from 'celestine/time';
import { localDayToUT as main } from '../../dist/events/local-day.js';
const { localDayToUT: previous } = await import(pathToFileURL(resolve(process.argv[2])));
const date = { year: 1970, month: 1, day: 1 };
const zones = Array.from({ length: 1024 }, (_, i) => t => t < -i ? 0 : 3600);
function sample(fn, count) {
  let total = 0;
  const start = performance.now();
  for (let i = 0; i < count; i++) total += fn(i).hours;
  if (!Number.isFinite(total)) throw new Error('invalid day');
  return performance.now() - start;
}
for (const [label, fns] of [
  ['synthetic gap (previous, current)', [previous, current].map(f => i => f(date, zones[i & 1023]))],
  ['Sao Paulo midnight gap (main, previous, current)', [main, previous, current].map(f =>
    () => f({ year: 2018, month: 11, day: 4 }, 'America/Sao_Paulo'))],
]) {
  const sizes = fns.map(f => {
    let n = 1;
    while (sample(f, n) < 15) n *= 2;
    return n;
  });
  const samples = fns.map(() => []);
  for (let r = 0; r < 15; r++) for (let j = 0; j < fns.length; j++) {
    const k = (j + r) % fns.length;
    samples[k].push(sample(fns[k], sizes[k]) * 1000 / sizes[k]);
  }
  console.log(process.version, label, 'µs', ...samples.map(xs => xs.sort((a,b) => a-b)[7].toFixed(3)));
}
