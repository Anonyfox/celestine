import { cases, strictCases, checkCalendarCycle } from './validation-cases.mjs';
import { nativeSamples } from './native-samples.mjs';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { createRequire } from 'node:module';
import test from 'node:test';
import * as esm from 'celestine/time';
import { readFileSync } from 'node:fs';
import * as previous from '../../src/time/index.ts';

const cjs = createRequire(import.meta.url)('celestine/time');

test('both package formats agree with the TypeScript implementation', () => {
  for (const api of [esm, cjs]) {
    for (const jd of [0, 2415020, 2451545, 2451545.012345, 2469807.5, 2488070]) {
      const centuries = previous.toJulianCenturies(jd);
      assert.equal(api.toJulianCenturies(jd), centuries);
      assert.equal(api.fromJulianCenturies(centuries), previous.fromJulianCenturies(centuries));
    }
  }
});

test('both package formats expose every time entry', () => {
  for (const api of [esm, cjs]) {
    assert.deepEqual(Object.keys(api).sort(), [...Object.keys(previous), 'asUT', 'asTT', 'resolveInstant', 'localDayToUT', 'zoneFromTZif'].sort());
    for (const [key, value] of Object.entries(previous)) {
      if (typeof value !== 'function') assert.deepEqual(api[key], value);
    }
    const ut = api.julianDate(2000, 1, 1, 12);
    assert.equal(api.toUT(api.toTT(ut)), ut);
    assert.equal(api.toTT(ut), previous.toTT(ut));
  }
});

test('native and JS agree on all USNO observations used by the accuracy gate', () => {
  const rows = ['historic_deltat.data', 'deltat.data'].flatMap(name => {
    const file = new URL(`../../src/time/__fixtures__/delta-t/${name}.json`, import.meta.url);
    return JSON.parse(readFileSync(file, 'utf8')).rows.filter(([year]) => year >= 1800);
  });
  const days = rows.map(([year]) => 2451545 + (year - 2000) * 365.25);
  const native = nativeSamples('deltaT', days);
  assert.equal(native.length, 1015);
  for (const [i, jd] of days.entries()) {
    assert.equal(esm.deltaTAt(jd), native[i]);
    assert.equal(esm.deltaTAt(jd), previous.deltaTAt(jd));
  }
});

test('civil offsets, rollover and the last Julian day before the Gregorian reform', () => {
  for (const api of [esm, cjs]) {
    assert.equal(api.julianDate(1582, 10, 4, 264), api.julianDate(1582, 10, 25));
    assert.equal(api.julianDate(1582, 10, 4, 24), api.julianDate(1582, 10, 15));
    assert.equal(api.toJulianDate({year: 1582, month: 10, day: 15, hour: 0, minute: 0,
      second: 0, timezone: 5.5}), api.julianDate(1582, 10, 4, 18, 30));
    assert.equal(api.julianDate(2000, 2, 27, 84), api.julianDate(2000, 3, 1, 12));
    assert.equal(api.fromJulianDate(api.julianDate(-100, 2, 29)).day, 29);
    assert.equal(api.isValidTime(NaN, 0, 0), false);
  }
});

test('angle normalization preserves the legacy rounding at the circle boundary', () => {
  for (const degrees of [-720, -360, -1e-14, -0, 0, 359.99999999999994, 360, 720, NaN]) {
    assert.equal(esm.normalizeAngle(degrees), previous.normalizeAngle(degrees));
  }
});

test('subseconds at the Julian epoch retain their fractional-day precision', () => {
  for (const second of [1e-9, 0.000001, 0.125, 1, 59.999]) {
    const expected = second / 86400;
    const actual = esm.julianDate(-4712, 1, 1, 12, 0, second);
    assert.ok(Math.abs(actual - expected) <= Number.EPSILON * expected);
  }
});

test('JS validation rejects fractional and nonfinite calendar fields', () => {
  const date = esm.fromJulianDate(2451545);
  for (const key of ['year', 'month', 'day']) {
    for (const value of [NaN, Infinity, 1.5]) {
      const bad = { ...date, [key]: value };
      assert.equal(esm.isValidDate(bad.year, bad.month, bad.day), false);
      const result = esm.validateCalendarDateTime(bad);
      assert.equal(result.valid, false);
      assert.ok(result.errors.some(message => message.includes(key)));
    }
  }
  assert.deepEqual(esm.validateCalendarDateTime(date), {valid: true, errors: []});
});

test('instants adjacent to midnight keep their civil day and a valid clock', () => {
  const prior = esm.fromJulianDate(0.5 - 2 ** -54);
  assert.deepEqual([prior.day, prior.hour, prior.minute], [1, 23, 59]);
  assert.ok(prior.second > 59.999999999 && prior.second < 60);
  assert.equal(esm.greenwichMeanSiderealTimeAt0h(-0.5 - 2 ** -53), esm.greenwichMeanSiderealTime(-1.5));
  assert.equal(esm.fromJulianDate(0.5).day, 2);
  assert.ok(Math.abs(esm.fromJulianDate(1e-9 / 86400).second - 1e-9) < 1e-24);
  for (const fraction of [-Number.MIN_VALUE, -(2 ** -40), 0, 0.5, 1 - 2 ** -53]) {
    const { hour, minute, second } = esm.fractionOfDayToTime(fraction);
    assert.ok(esm.isValidTime(hour, minute, second));
  }
});

test('calendar validation preserves every ordered diagnostic and rejects malformed numeric fields', () => {
  for (const { validateCalendarDateTime: validate } of [esm, cjs]) {
    for (const rows of Object.values(cases)) {
      for (const { date, errors } of rows) assert.deepEqual(validate(date), { valid: !errors.length, errors });
    }
    assert.deepEqual(checkCalendarCycle(validate), { accepted: 146097, checked: 158400 });
    for (const { date, errors } of strictCases) assert.deepEqual(validate(date), { valid: false, errors });
    const date = cases.valid[0].date;
    validate(date).errors.push('caller mutation');
    assert.deepEqual(validate(date), { valid: true, errors: [] });
  }
});

test('mutating exported calendar tables leaves validation independent', () => {
  for (const api of [esm, cjs]) {
    const { DAYS_IN_MONTH: lengths, DAYS_IN_MONTH_LEAP: leap, MONTH_NAMES: names } = api;
    const saved = [lengths[2], leap[2], names[2]];
    try {
      lengths[2] = 4;
      assert.equal(leap[2], 29);
      leap[2] = 5;
      names[2] = 'modified';
      assert.equal(api.daysInMonth(2000, 2), 29);
      assert.equal(api.daysInMonth(1900, 2), 28);
      const date = { year: 1900, month: 2, day: 29, hour: 0, minute: 0, second: 0 };
      assert.deepEqual(api.validateCalendarDateTime(date).errors, ["Invalid day: February 29 doesn't exist in 1900"]);
    } finally {
      [lengths[2], leap[2], names[2]] = saved;
    }
  }
});

test('out-of-range timezone diagnostics retain the supplied number', () => {
  for (const api of [esm, cjs]) {
    const date = api.fromJulianDate(2451545);
    for (const timezone of [-12 - 2 ** -49, 14 + 2 ** -49, 15 - 2 ** -49, 15 + 2 ** -49, Infinity, NaN]) {
      assert.deepEqual(api.validateCalendarDateTime({ ...date, timezone }), {
        valid: false, errors: [`Unusual timezone offset: ${timezone} (expected -12 to +14)`],
      });
    }
  }
});

test('native number diagnostics match ECMAScript at binary64 and decimal boundaries', () => {
  const values = [0, -0, NaN, Infinity, -Infinity, 15 + 2 ** -49, -(15 + 2 ** -49),
    -Number.MIN_VALUE, -Number.MAX_VALUE, -1e-6, -1e-7, 1e20, 1e21, 1e23];
  const bits = new DataView(new ArrayBuffer(8));
  function adjacent(x) {
    bits.setFloat64(0, x);
    const raw = bits.getBigUint64(0);
    for (const delta of [-1n, 0n, 1n]) {
      bits.setBigUint64(0, raw + delta);
      values.push(-bits.getFloat64(0));
    }
  }
  for (let e = -1074; e <= 1023; e++) adjacent(2 ** e);
  for (let e = -323; e <= 308; e++) adjacent(10 ** e);
  for (const x of [0.01, 0.1, 0.99, 99.99, 999999.99, 1e6, 1e9, 2 ** 53]) adjacent(x);
  let seed = 0x31415926;
  function word() {
    seed ^= seed << 13;
    seed ^= seed >>> 17;
    seed ^= seed << 5;
    return seed >>> 0;
  }
  for (let i = 0; i < 8192; i++) {
    bits.setUint32(0, word());
    bits.setUint32(4, word());
    values.push(-Math.abs(bits.getFloat64(0)));
  }
  const lines = execFileSync(fileURLToPath(new URL('../../_build/default/ocaml/test/fixture_reader.exe', import.meta.url)),
    ['hourDiagnostic'], { input: values.map(x => Object.is(x, -0) ? '-0' : String(x)).join('\n') + '\n', encoding: 'utf8', maxBuffer: 4 * 1024 * 1024 }).trimEnd().split('\n');
  assert.equal(lines.length, values.length);
  for (const [i, hour] of values.entries()) {
    const expected = hour >= 0 && hour < 24 ? 'valid' : `Hour must be between 0 and 23, got ${hour}`;
    assert.equal(lines[i], expected);
    assert.equal(esm.validateCalendarDateTime({ year: 2000, month: 1, day: 1, hour, minute: 0, second: 0 }).errors[0] ?? 'valid', expected);
  }
});

test('ESM and CommonJS expose the same root and subpath namespaces', async () => {
  const require = createRequire(import.meta.url);
  const root = await import('celestine');
  const common = require('celestine');
  assert.deepEqual(Object.keys(common).sort(), Object.keys(root).sort());
  assert.equal(common.CelestialBody, common.ephemeris.CelestialBody);
  assert.equal(root.CelestialBody, root.ephemeris.CelestialBody);
  for (const name of Object.keys(root).filter((key) => key !== 'CelestialBody')) {
    const subpath = 'celestine/' + name;
    const es = await import(subpath);
    const cjs = require(subpath);
    assert.equal(root[name], es);
    assert.equal(common[name], cjs);
    assert.ok(!('default' in cjs) && !('default' in es));
    assert.deepEqual(Object.keys(cjs).sort(), Object.keys(es).sort());
  }
});

test('civil noon follows the independent day count across complete leap cycles', () => {
  // Start at independently known JDNs. Increment one day at a time using
  // civil month lengths, so this oracle never evaluates the runtime formula.
  const checks = [];
  function check(year, month, day, expected) {
    const jd = esm.julianDate(year, month, day, 12);
    assert.equal(jd, expected);
    const date = esm.fromJulianDate(jd);
    assert.deepEqual([date.year, date.month, date.day, date.hour], [year, month, day, 12]);
    checks.push([year, month, day, expected].join(' '));
  }
  function years(first, count, jd, gregorian) {
    for (let year = first; year < first + count; year++) {
      const leap = year % 4 === 0 && (!gregorian || year % 100 !== 0 || year % 400 === 0);
      const lengths = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
      for (let month = 1; month <= 12; month++)
        for (let day = 1; day <= lengths[month - 1]; day++) check(year, month, day, jd++);
    }
  }
  years(2000, 400, 2451545, true);
  years(-4712, 4, 0, false);
  const earliest = -(2 ** 31);
  years(earliest, 1, (earliest + 4712) / 4 * 1461, false);
  check(1582, 10, 4, 2299160);
  check(1582, 10, 15, 2299161);
  const reader = fileURLToPath(new URL('../../_build/default/ocaml/test/fixture_reader.exe', import.meta.url));
  execFileSync(reader, ['calendarNoon'], { input: checks.join('\n') + '\n' });
});

const fittedKnots = readFileSync(new URL('../test/time/affine-knots.tsv', import.meta.url), 'utf8')
  .trim().split('\n').filter(line => !line.startsWith('#')).map(line => {
    const [year, offset] = line.split('\t');
    return { year: Number(year), offset: BigInt(offset) };
  });

test('UT and TT conversion stays within one JD step across every model join', () => {
  const knots = fittedKnots.map(knot => knot.year);
  const years = [-500, 500, 1000, 1501, 1600, 1699, 1700, ...knots, 2800];
  assert.equal(years.length, 57);
  const dates = years.flatMap(y => {
    const ut = 2451545 + (y-2000)*365.25;
    return [ut, esm.toTT(ut)].flatMap(t => {
      const ulp = 2 ** (Math.floor(Math.log2(t))-52);
      return [-1, -ulp, 0, ulp, 1].map(offset => t+offset);
    });
  });
  // Adjoining binary64 instants near half-ULP thresholds, found by the
  // rational-model audit. A deterministic inverse cannot undo a collision.
  dates.push(1538419.0002641375, 1538419.0002641378, 2341603.77655347,
    2341603.7765534706, 2341603.77665596,
    // Native multiply-add contraction used to select the adjacent JD here.
    2269284.754520839, 2269284.7568042334, 2305444.063197436, 2305444.526263971);
  const reader = fileURLToPath(new URL('../../_build/default/ocaml/test/fixture_reader.exe', import.meta.url));
  const native = execFileSync(reader, ['scales'], {input:dates.join('\n')+'\n',encoding:'utf8'}).trim().split('\n');
  for (const [i,t] of dates.entries()) {
    const [,tt,ut,utCycle,ttCycle] = native[i].split(' ').map(Number);
    assert.deepEqual([esm.toTT(t),esm.toUT(t),esm.toUT(esm.toTT(t)),esm.toTT(esm.toUT(t))],
      [tt,ut,utCycle,ttCycle]);
    assert.ok(Math.max(Math.abs(utCycle-t),Math.abs(ttCycle-t))*86400 < 0.00004025);
  }
});

test('both binaries satisfy the rational affine inverse on every fitted interval', () => {
  const ticks = 1n << 31n;
  const scale = 86400n * 100000000n;
  const origin = 2451545;
  const knotTicks = year => BigInt((year - 2000) * 365.25 * Number(ticks));
  const abs = n => n < 0n ? -n : n;
  const floor = (n, d) => n / d - (n % d < 0n ? 1n : 0n);
  let seed = 0x6a09e667;
  function draw() {
    seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0;
    return BigInt(seed);
  }
  const cases = [];
  for (let i = 1; i < fittedKnots.length; i++) {
    const { year, offset: a } = fittedKnots[i-1];
    const { year: end, offset: b } = fittedKnots[i];
    const left = knotTicks(year) * scale + a*ticks;
    const right = knotTicks(end) * scale + b*ticks;
    const width = right-left;
    const first = floor(left,scale)+1n, last = floor(right,scale);
    const points = [first, first+1n, last-1n, last];
    for (let j = 0; j < 32; j++) points.push(first + (last-first)*draw()/0xffffffffn);
    for (const t of points) {
      // The exact offset in JD ticks is numerator/denominator.
      const numerator = (a*width + (b-a)*(t*scale-left))*ticks;
      cases.push({ jd: origin + Number(t)/Number(ticks), t, numerator, denominator: scale*width });
    }
  }
  const reader = fileURLToPath(new URL('../../_build/default/ocaml/test/fixture_reader.exe', import.meta.url));
  const native = execFileSync(reader, ['scales'], {input: cases.map(c => c.jd).join('\n')+'\n', encoding:'utf8'})
    .trim().split('\n');
  for (const [i,{jd,t,numerator,denominator}] of cases.entries()) {
    const ut = esm.toUT(jd);
    assert.equal(ut, Number(native[i].split(' ')[2]));
    const recovered = BigInt((ut-origin)*Number(ticks));
    const error = abs((t-recovered)*denominator-numerator);
    assert.ok(2n * error <= denominator, `non-nearest UT at ${jd}`);
    assert.ok(error*86400n*1000000000n <= 20121n*ticks*denominator, String(jd));
  }
});

test('native six-place formatters agree with ECMAScript at ties and notation boundaries', () => {
  const values = [-0, 0, NaN, Infinity, -Infinity, 1e21, -1e21, 1e20, 1e-300, -1e-300];
  for (let k = -257; k <= 257; k++) {
    const x = k / 128;
    const step = Math.abs(x) * Number.EPSILON;
    values.push(x, x - step, x + step);
  }
  const input = values.map(x => Object.is(x, -0) ? '-0' : String(x)).join('\n') + '\n';
  const reader = fileURLToPath(new URL('../../_build/default/ocaml/test/fixture_reader.exe', import.meta.url));
  const native = execFileSync(reader, ['format'], { input, encoding: 'utf8' }).trimEnd().split('\n');
  values.forEach((x, i) => {
    const jd = 'JD ' + x.toFixed(6);
    const sidereal = x.toFixed(6) + '° (' + (x / 15).toFixed(6) + 'h)';
    assert.equal(native[2*i], jd);
    assert.equal(native[2*i+1], sidereal);
    assert.equal(esm.formatJulianDate(x), jd);
    assert.equal(esm.formatSiderealTime(x), sidereal);
  });
});

test('fractional calendar bounds against integer arithmetic on the binary64 grid', () => {
  const view = new DataView(new ArrayBuffer(8));
  const unit = 1n << 1074n;
  const bits = x => { view.setFloat64(0, x); return view.getBigUint64(0); };
  const decodeBits = b => { view.setBigUint64(0, b); return view.getFloat64(0); };
  function exact(x) {
    const b = bits(Math.abs(x)), e = b >> 52n;
    const frac = b & ((1n << 52n) - 1n);
    const ticks = e === 0n ? frac : ((1n << 52n) + frac) << (e - 1n);
    return x < 0 ? -ticks : ticks;
  }
  const abs = n => n < 0n ? -n : n;
  const cases = [];
  for (const [year, noon] of [[-4712, 0], [2000, 2451545]]) {
    for (let m = -1439; m < 1440; m++) {
      const t = noon + m / 1440, b = bits(t);
      const near = [-1n, 0n, 1n].map(n => b === 0n && n < 0n ? -Number.MIN_VALUE : decodeBits(b+n));
      for (const jd of near) cases.push({ year, noon, jd,
        hour: ((m+1439)%337)/4, minute: (1439-m)%60, second: (m+1439)%599/10,
        timezone: ((m+1439)%105)/4-12 });
    }
  }
  const input = cases.map(c => [c.jd,c.year,c.hour,c.minute,c.second,c.timezone].join(' ')).join('\n')+'\n';
  const reader = fileURLToPath(new URL('../../_build/default/ocaml/test/fixture_reader.exe', import.meta.url));
  const rows = execFileSync(reader, ['calendarClock'], { input, encoding:'utf8', maxBuffer: 8*1024*1024 }).trimEnd().split('\n');
  cases.forEach(({year,noon,jd,hour,minute,second,timezone}, i) => {
    const [y,m,d,h,n,s,enc] = rows[i].split(' ').map(Number);
    const c = esm.fromJulianDate(jd);
    const js = esm.toJulianDate({year,month:1,day:1,hour,minute,second,timezone});
    for (const [cy,cm,cd,ch,cn,cs,encoded] of [[y,m,d,h,n,s,enc],[c.year,c.month,c.day,c.hour,c.minute,c.second,js]]) {
      const elapsed = exact(jd)-exact(noon);
      const day = elapsed < -unit/2n ? -1 : elapsed >= unit/2n ? 1 : 0;
      assert.deepEqual([cy,cm,cd], day < 0 ? [year-1,12,31] : [year,1,1+day]);
      assert.ok(ch >= 0 && ch < 24 && cn >= 0 && cn < 60 && cs >= 0 && cs < 60);
      const decoded = BigInt(day)*86400n*unit + (exact(ch)-12n*unit)*3600n + exact(cn)*60n + exact(cs);
      assert.ok(abs(decoded - elapsed*86400n) * 10n**12n < 11n*unit);
      const trueSeconds = (exact(hour)-exact(timezone)-12n*unit)*3600n + exact(minute)*60n + exact(second);
      const error = abs((exact(encoded)-exact(noon))*86400n-trueSeconds);
      const next = decodeBits(bits(Math.abs(encoded))+1n);
      const ulp = exact(next)-exact(Math.abs(encoded));
      assert.ok(2n*error*10n**9n <= 86400n*ulp*10n**9n + 2n*unit);
    }
  });
});
