// Run after building the repository and the preview. Exercise the public ESM
// entries with identical varying inputs. Construction is outside the timer.
import { pathToFileURL } from 'node:url';
import { resolve } from 'node:path';
const baseline = await import(process.argv[2] ? pathToFileURL(resolve(process.argv[2])) : '../../dist/time/index.js');
import * as port from 'celestine/time';
const previous = process.argv[4] ? await import(pathToFileURL(resolve(process.argv[4]))) : undefined;
import { performance } from 'node:perf_hooks';

const dates = Array.from({ length: 1024 }, (_, i) => ({
  year: 1800 + i % 227, month: 1 + i % 12, day: 1 + i % baseline.daysInMonth(1800 + i % 227, 1 + i % 12),
  hour: i % 24, minute: i % 60, second: (i % 590) / 10, timezone: (i % 25 - 12) / 2,
}));
const days = dates.map(baseline.toJulianDate);
const historicalTT = dates.map((_, i) => 2451545 + (-4000 + 4*i) * 365.25);
const invalidDates = dates.map((date, i) => ({ ...date, second: 60 + i % 60 }));
const rotations = dates.map((_, i) => (i - 512) * 0.6875);
const workloads = {
  normalizeNear: api => i => api.normalizeAngle(rotations[i]),
  normalizeDistant: api => i => api.normalizeAngle(rotations[i] * 5000),
  calendar: api => i => api.toJulianDate(dates[i]),
  inverseCalendar: api => i => api.fromJulianDate(days[i]).second,
  sidereal: api => i => api.greenwichMeanSiderealTime(days[i]),
  deltaTHistoric: api => i => api.deltaT(-2000 + i * 4, 1 + i % 12),
  deltaT: api => i => api.deltaTAt(days[i]),
  toTT: api => i => api.toTT(days[i]),
  toUT: api => i => api.toUT(days[i]),
  historicalToUT: api => i => api.toUT(historicalTT[i]),
  validation: api => i => Number(api.validateCalendarDateTime(dates[i]).valid),
  invalidValidation: api => i => api.validateCalendarDateTime(invalidDates[i]).errors[0].length,
  civilToScalesAndRotation: api => i => {
    const ut = api.toJulianDate(dates[i]);
    return api.toTT(ut) + api.greenwichMeanSiderealTime(ut);
  },
};

function measure(fn, count) {
  let sum = 0;
  const start = performance.now();
  for (let i = 0; i < count; i++) sum += fn(i & 1023);
  const elapsed = performance.now() - start;
  if (!Number.isFinite(sum)) throw new Error('Invalid result');
  return elapsed;
}
const median = xs => {
  const values = xs.toSorted((a, b) => a - b);
  const mid = values.length / 2;
  return (values[mid - 1] + values[mid]) / 2;
};
console.log(process.version, process.platform, process.arch, previous ? 'main / previous / current' : 'baseline / current',
  'ns/op and paired current-to-baseline ratio [p25,p75]');
for (const [name, workload] of Object.entries(workloads)) {
  if (process.argv[3] && name !== process.argv[3]) continue;
  const functions = (previous ? [baseline, previous, port] : [baseline, port]).map(workload);
  let count = 16384;
  while (Math.min(...functions.map(fn => measure(fn, count))) < 20) count *= 2;
  const samples = functions.map(() => []);
  for (let r = 0; r < 16; r++) {
    for (let i = 0; i < functions.length; i++) {
      const k = (r + i) % functions.length;
      samples[k].push(measure(functions[k], count) * 1e6 / count);
    }
  }
  function paired(base) {
    const ratios = samples.at(-1).map((current, i) => current / base[i]).sort((a,b) => a-b);
    return median(ratios).toFixed(3) + ' [' + ratios[4].toFixed(3) + ',' + ratios[11].toFixed(3) + ']';
  }
  const times = samples.map(xs => median(xs).toFixed(2));
  console.log(name, ...times, 'vs main', paired(samples[0]),
    ...(previous ? ['vs previous', paired(samples[1])] : []));
}
