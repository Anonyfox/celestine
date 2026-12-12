import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import {
  findAscendantSigns,
  getSignsDuring,
  findVoidOfCourseMoon,
  findSignIngresses,
} from 'celestine/events';
import { localDayToUT, zoneFromTZif } from 'celestine/time';
const zone = (name) =>
  zoneFromTZif(readFileSync(new URL('../test/zoneinfo/' + name, import.meta.url)));
const fixture = (file) =>
  JSON.parse(readFileSync(new URL('../../src/events/__fixtures__/' + file, import.meta.url)));
test('IANA civil-day boundaries and historical offsets', () => {
  for (const row of fixture('local-day/iana.json')) {
    const [year, month, day] = row.date.split('-').map(Number);
    const run = () => localDayToUT({ year, month, day }, zone(row.zone));
    if (!row.start) {
      assert.throws(run);
      continue;
    }
    const r = run(),
      jd = ([y, m, d, h, n, s]) => Date.UTC(y, m - 1, d, h, n, s) / 86400000 + 2440587.5;
    assert.deepEqual(
      [r.startJD, r.endJD, r.startOffset, r.endOffset],
      [jd(row.start), jd(row.end), row.startOffset, row.endOffset],
      row.zone,
    );
    assert.ok(Math.abs(r.hours - row.hours) < 2e-8);
  }
  assert.throws(() => localDayToUT({ year: 1900, month: 2, day: 29 }, 'UTC'));
  assert.throws(() => localDayToUT({ year: 2024, month: 2, day: 29 }, 'No/Such_Zone'));
});
test('a decoded zone owns its transitions and future rule', () => {
  const bytes = readFileSync(new URL('../test/zoneinfo/Europe/Berlin', import.meta.url));
  const resolve = zoneFromTZif(bytes);
  const epochs = [-2422056000, 0, 1722470400, 7289654400];
  const offsets = epochs.map(resolve);
  bytes.fill(0);
  assert.deepEqual(epochs.map(resolve), offsets);
});
test('ERFA Ascendant intervals cover the window in chronological order', () => {
  for (const c of fixture('ascendant-signs.json').cases) {
    const query = (start, end) => findAscendantSigns(start, end, c.latitude, c.longitude);
    const spans = query(c.start, c.end);
    assert.equal(spans.length, c.boundaries.length + 1);
    assert.equal(spans[0].start, c.start);
    assert.equal(spans.at(-1).end, c.end);
    for (const [i, b] of c.boundaries.entries()) {
      const s = spans[i + 1];
      assert.equal(s.sign, b.sign);
      assert.ok(Math.abs(s.start - b.jd) * 86400 < 0.001);
      assert.equal(spans[i].end, s.start);
      assert.equal(query(s.start, s.start)[0].sign, s.sign);
    }
  }
  assert.throws(() => findAscendantSigns(2451545, 2451546, 67, 0));
});
test('retrograde re-entry survives equal endpoint signs', () => {
  const [r] = getSignsDuring(2460275, 2460310, { bodies: ['Mercury'] });
  assert.deepEqual(r.ingresses, findSignIngresses('Mercury', 2460275, 2460310));
  assert.equal(r.startSign, r.endSign);
  assert.equal(r.ingresses.length, 2);
  assert.ok(r.ingresses.some((e) => e.retrograde));
  assert.deepEqual(getSignsDuring(2451545, 2451545, { bodies: [] }), []);
});
test('void periods are complete even for a query strictly inside one', () => {
  const a = 2460035.5,
    b = a + 32;
  const empty = findVoidOfCourseMoon(a, b, { bodies: ['Moon'] });
  for (const p of empty) {
    assert.equal(p.lastAspect, undefined);
    assert.ok(p.end - p.start > 1.5);
  }
  const periods = findVoidOfCourseMoon(a, b);
  assert.ok(periods.length >= 12);
  for (const p of periods) {
    const t = (p.start + p.end) / 2,
      [same] = findVoidOfCourseMoon(t, t);
    assert.ok(
      Math.abs(same.start - p.start) * 86400 < 0.001 && Math.abs(same.end - p.end) * 86400 < 0.001,
    );
    assert.equal(same.lastAspect?.body, p.lastAspect?.body);
  }
});

import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { getPosition } from 'celestine/ephemeris';
const reader = fileURLToPath(
  new URL('../../_build/default/ocaml/test/interval_reader.exe', import.meta.url),
);
const native = (lines) =>
  execFileSync(reader, { input: lines.join('\n') + '\n', encoding: 'utf8' })
    .trim()
    .split('\n');
test('native intervals agree with the generated package', () => {
  for (const c of fixture('ascendant-signs.json').cases) {
    const rows = native([`asc ${c.start} ${c.end} ${c.latitude} ${c.longitude}`]);
    const spans = findAscendantSigns(c.start, c.end, c.latitude, c.longitude);
    assert.equal(rows.length, spans.length);
    rows.forEach((row, i) => {
      const [s, t] = row.split(' ').map(Number);
      assert.equal(s, spans[i].sign);
      assert.ok(Math.abs(t - spans[i].start) * 86400 < 0.001);
    });
  }
  const spans = findVoidOfCourseMoon(2460035.5, 2460125.5),
    rows = native(['void 2460035.5 2460125.5']);
  assert.equal(rows.length, spans.length);
  rows.forEach((row, i) => {
    const [s, a, b] = row.split(' ').map(Number);
    assert.equal(s, spans[i].sign);
    assert.ok(Math.max(Math.abs(a - spans[i].start), Math.abs(b - spans[i].end)) * 86400 < 0.001);
  });
});
const zoneDir = fileURLToPath(new URL('../test/zoneinfo', import.meta.url));
test('native TZif, including recurring rules after 2038', () => {
  const rows = [
    ...fixture('local-day/iana.json'),
    ...['Europe/Berlin', 'Australia/Lord_Howe', 'America/New_York', 'Asia/Kathmandu'].flatMap(
      (zone) => ['2140-01-01', '2140-07-01'].map((date) => ({ date, zone })),
    ),
  ];
  const outputs = native(
    rows.map((r) => 'day ' + zoneDir + '/' + r.zone + ' ' + r.date.split('-').join(' ')),
  );
  rows.forEach((r, i) => {
    const [year, month, day] = r.date.split('-').map(Number);
    if (r.hours === undefined && !r.date.startsWith('2140')) {
      assert.equal(outputs[i], 'Skipped local date');
      return;
    }
    const v = localDayToUT({ year, month, day }, zone(r.zone));
    assert.deepEqual(
      outputs[i].split(' ').map(Number),
      [v.startJD, v.endJD, v.startOffset, v.endOffset],
      r.zone + ' ' + r.date,
    );
  });
});

test('three months of void periods agree with an independent ten-minute angular scan', () => {
  const a = 2460035.5,
    b = a + 90,
    partners = ['Sun', 'Mercury', 'Venus', 'Mars', 'Jupiter', 'Saturn'];
  const wrap = (x) => ((x + 540) % 360) - 180;
  const at = (t) => {
    const lon = (body) => getPosition(body, t, { includeSpeed: false }).longitude,
      m = lon('Moon');
    return partners.map((p) => wrap(m - lon(p)));
  };
  const edges = findSignIngresses('Moon', a - 4, b + 4),
    hits = [];
  let t = edges[0].jd,
    l = at(t);
  while (t < edges.at(-1).jd) {
    const u = Math.min(edges.at(-1).jd, t + 1 / 144),
      r = at(u);
    for (let i = 0; i < partners.length; i++)
      for (const angle of [0, 60, 90, 120, 180, 240, 270, 300]) {
        const x = wrap(l[i] - angle),
          y = wrap(r[i] - angle);
        if (x * y < 0 && Math.abs(x - y) < 180)
          hits.push({
            t: t - (x * (u - t)) / (y - x),
            body: partners[i],
            angle: Math.min(angle, 360 - angle),
          });
      }
    t = u;
    l = r;
  }
  hits.sort((x, y) => x.t - y.t);
  const expected = edges
    .slice(1)
    .map((e, i) => {
      const last = hits.filter((h) => h.t >= edges[i].jd && h.t < e.jd).at(-1);
      return { start: last?.t ?? edges[i].jd, end: e.jd, last };
    })
    .filter((p) => p.start <= b && p.end >= a);
  const got = findVoidOfCourseMoon(a, b);
  assert.equal(got.length, expected.length);
  let worst = 0;
  got.forEach((p, i) => {
    const r = expected[i];
    assert.equal(p.lastAspect?.body, r.last?.body);
    assert.equal(p.lastAspect?.angle, r.last?.angle);
    worst = Math.max(worst, Math.abs(p.start - r.start) * 86400);
    assert.ok(worst < 0.1);
  });
  console.log(
    '90-day lunar scan',
    got.length,
    'periods; maximum start difference',
    worst,
    'seconds',
  );
});

test('explicit zone rules keep the computation independent of host tzdata', () => {
  const d = { year: 0, month: 2, day: 29 };
  assert.deepEqual(
    localDayToUT(d, () => 0),
    localDayToUT(d, 'UTC'),
  );
  assert.throws(() => localDayToUT(d, () => NaN));
  assert.throws(() => localDayToUT(d, () => 86401));
});

test('sign occupancy preserves retrograde orientation and covers the entire window', () => {
  const [r] = getSignsDuring(2460275, 2460310, { bodies: ['Mercury'] });
  assert.deepEqual(
    r.spans.map((s) => s.sign),
    [8, 9, 8],
  );
  for (let i = 0; i < r.spans.length; i++) {
    const s = r.spans[i];
    assert.equal(s.start, i ? r.spans[i - 1].end : 2460275);
    assert.equal(s.sign, Math.floor(getPosition('Mercury', (s.start + s.end) / 2).longitude / 30));
  }
  assert.equal(r.spans.at(-1).end, 2460310);
});
test('rapidly rising signs remain ordered just inside both polar circles', () => {
  for (const lat of [-66.55, 66.55])
    for (const includeNutation of [true, false]) {
      const s = findAscendantSigns(2451545, 2451546, lat, 0, { includeNutation });
      assert.ok(s.length >= 13);
      for (let i = 1; i < s.length; i++) {
        assert.equal(s[i].sign, (s[i - 1].sign + 1) % 12);
        assert.ok(s[i].end > s[i].start);
        const t = (s[i].start + s[i].end) / 2;
        assert.equal(findAscendantSigns(t, t, lat, 0, { includeNutation })[0].sign, s[i].sign);
      }
    }
});

test('named zone adapter resolves DST using host ICU and rejects an unknown zone', () => {
  const day = localDayToUT({ year: 2024, month: 3, day: 31 }, 'Europe/Berlin');
  assert.equal(day.hours, 23);
  assert.throws(() => zoneFromTZif(Uint8Array.of(0, 1, 2)));
});

test('extended-body and historical lunar searches agree with ordinary aspect crossings', async () => {
  const { findCrossings } = await import('celestine/events');
  for (const [a, body] of [
    [2460300, 'Chiron'],
    [2360000, 'Venus'],
  ]) {
    const b = a + 30,
      edges = findSignIngresses('Moon', a - 4, b + 4);
    const hits = findCrossings(
      'Moon',
      [0, 60, 90, 120, 180, 240, 270, 300],
      edges[0].jd,
      edges.at(-1).jd,
      { relativeTo: body },
    );
    const expected = edges
      .slice(1)
      .map((e, i) => ({
        end: e.jd,
        start: hits.filter((h) => h.jd >= edges[i].jd && h.jd < e.jd).at(-1)?.jd ?? edges[i].jd,
      }))
      .filter((p) => p.start <= b && p.end >= a);
    assert.deepEqual(
      findVoidOfCourseMoon(a, b, { bodies: [body, body, 'Moon'] }).map(({ start, end }) => ({
        end,
        start,
      })),
      expected,
    );
  }
});

test('ESM and CommonJS expose the same interval and pinned-zone results', async () => {
  const { createRequire } = await import('node:module');
  const require = createRequire(import.meta.url),
    e = require('celestine/events'),
    t = require('celestine/time');
  const day = { year: 2026, month: 3, day: 29 },
    bytes = readFileSync(new URL('../test/zoneinfo/Europe/Berlin', import.meta.url));
  assert.deepEqual(
    t.localDayToUT(day, t.zoneFromTZif(bytes)),
    localDayToUT(day, zoneFromTZif(bytes)),
  );
  assert.deepEqual(
    e.findAscendantSigns(2451545, 2451546, 52, 13),
    findAscendantSigns(2451545, 2451546, 52, 13),
  );
  assert.deepEqual(e.getSignsDuring(2451545, 2451546), getSignsDuring(2451545, 2451546));
  assert.deepEqual(
    e.findVoidOfCourseMoon(2451545, 2451550),
    findVoidOfCourseMoon(2451545, 2451550),
  );
});

test('midnight resolves to the earliest UTC second across a single clock change', () => {
  const date = { year: 1970, month: 1, day: 1 };
  const epoch = 2440587.5;
  for (const before of [-3600, -30, 0, 30, 3600]) {
    for (const after of [-3600, -30, 0, 30, 3600]) {
      for (const center of [0, 86400]) {
        for (const cut of [center - before, center - after, center - (before + after) / 2]) {
          for (const transition of [cut - 1, cut, cut + 1]) {
            const offset = t => t < transition ? before : after;
            const result = localDayToUT(date, offset);
            // Enumerate the two constant-offset segments independently.
            const expected = target => Math.min(
              target - before < transition ? target - before : Infinity,
              Math.max(transition, target - after),
            );
            assert.equal(result.startJD, epoch + expected(0) / 86400);
            assert.equal(result.endJD, epoch + expected(86400) / 86400);
            assert.equal(result.startOffset, offset(expected(0)) / 60);
            assert.equal(result.endOffset, offset(expected(86400)) / 60);
          }
        }
      }
    }
  }
});

test('TZif lookup agrees with a linear walk across negative, zero and positive transition seconds', () => {
  for (const n of [0, 1, 2, 3, 7, 8, 9, 63, 64, 65]) {
    const bytes = Buffer.alloc(44 + 5 * n + 2 * 6 + 4);
    bytes.write('TZif');
    bytes.writeInt32BE(n, 32);
    bytes.writeInt32BE(2, 36);
    bytes.writeInt32BE(4, 40);
    const transitions = Array.from({ length: n }, (_, i) => (i - Math.floor(n / 2)) * 17);
    for (const [i, t] of transitions.entries()) {
      bytes.writeInt32BE(t, 44 + 4 * i);
      bytes[44 + 4 * n + i] = 1 - (i % 2);
    }
    const types = 44 + 5 * n;
    bytes.writeInt32BE(-120, types);
    bytes.writeInt32BE(420, types + 6);
    bytes.write('UTC', types + 12);
    const at = zoneFromTZif(bytes);
    for (const t of [-1e9, 1e9, ...transitions.flatMap(x => [x - 0.5, x, x + 0.5])]) {
      const elapsed = transitions.filter(x => x <= t).length;
      assert.equal(at(t), elapsed % 2 ? 420 : -120);
    }
  }
});

test('Berlin recurring transitions agree at the exact second throughout a Gregorian era', () => {
  const offset = zone('Europe/Berlin');
  // Berlin's pinned POSIX tail uses the last Sunday of March and October at 01:00 UTC.
  for (let year = 2400; year < 2800; year++) {
    for (const [month, before, after] of [[2, 3600, 7200], [9, 7200, 3600]]) {
      const last = new Date(Date.UTC(year, month + 1, 0, 1));
      const cut = last.getTime() / 1000 - 86400 * last.getUTCDay();
      assert.equal(offset(cut - 1), before);
      assert.equal(offset(cut), after);
    }
  }
});

import { mkdtempSync, writeFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

function tzif64(transitions, tail) {
  function block(width, times) {
    const bytes = Buffer.alloc(44 + times.length * (width + 1) + 2 * 6 + 4);
    bytes.write('TZif3');
    bytes.writeInt32BE(times.length, 32);
    bytes.writeInt32BE(2, 36);
    bytes.writeInt32BE(4, 40);
    times.forEach((v, i) => {
      bytes.writeBigInt64BE(v, 44 + width * i);
      bytes[44 + width * times.length + i] = 1 - i % 2;
    });
    const types = 44 + (width + 1) * times.length;
    bytes.writeInt32BE(3600, types + 6);
    bytes.write('UTC', types + 12);
    return bytes;
  }
  return Buffer.concat([block(4, []), block(8, transitions), Buffer.from('\n' + tail + '\n')]);
}

test('signed 64-bit transition ownership and POSIX year spills on both targets', () => {
  const dir = mkdtempSync(join(tmpdir(), 'celestine-time-'));
  const check = (bytes, samples) => {
    const path = join(dir, 'zone');
    writeFileSync(path, bytes);
    const at = zoneFromTZif(bytes);
    const out = native(samples.map(([t]) => 'offset ' + path + ' ' + t));
    samples.forEach(([t, expected], i) => {
      if (expected === 'invalid') assert.throws(() => at(t));
      else assert.equal(at(t), expected);
      assert.equal(out[i], String(expected));
    });
  };
  try {
    const edge = 2n ** 53n;
    const cuts = [ -(2n**63n), -edge-1n, -edge+(2n**32n)-1n, -1n, 0n,
      edge+1n, edge+2n, edge+3n, 2n**63n-1n];
    const queries = cuts.flatMap(c => [-4n,-2n,-1n,0n,1n,2n,4n].map(n => Number(c+n)));
    queries.push(-1.0000000000000002, -Number.MIN_VALUE, 0.25);
    check(tzif64(cuts, ''), queries.map(t => {
      const q = BigInt(Math.floor(t));
      return [t, q >= cuts.at(-1) ? 'invalid' : cuts.filter(c => c <= q).length % 2 * 3600];
    }));
    // End of the previous nominal season falls in January two labels after its start.
    const jan = Date.UTC(2400, 0, 1) / 1000;
    check(tzif64([], 'STD0DST,J365/72,J365/49'), [
      [jan, 3600], [jan+86400-1, 3600], [jan+86400, 0], [jan+2*86400, 3600],
      [jan+12622780800, 3600], [jan-2*12622780800, 3600],
    ]);
    // Sort actual instants independently. A fourth-of-January rule can
    // change order relative to the first Sunday of January across years.
    const changes = [];
    for (let year = 2398; year <= 2412; year++) {
      const first = new Date(Date.UTC(year, 0, 1));
      const sunday = (7 - first.getUTCDay()) % 7;
      changes.push([first / 1000 + sunday * 86400, 3600]);
      changes.push([Date.UTC(year, 0, 4) / 1000 - 3600, 0]);
    }
    changes.sort((a,b) => a[0] - b[0]);
    const instants = changes.slice(3, -3).flatMap(([t]) => [t-1,t,t+1]);
    check(tzif64([], 'STD0DST,M1.1.0/0,J4/0'), instants.map(t =>
      [t,changes.findLast(([cut]) => cut <= t)[1]]));
    // Southern season with both transitions in separated interior months.
    // The local clock jumps at 02:00 standard and returns at 03:00 daylight.
    const firstSunday = month => {
      const first = Date.UTC(2400, month, 1);
      return first / 1000 + (7 - new Date(first).getUTCDay()) % 7 * 86400;
    };
    const autumn = firstSunday(3) - 8 * 3600;
    const spring = firstSunday(9) - 8 * 3600;
    check(tzif64([], 'AEST-10AEDT,M10.1.0/2,M4.1.0/3'), [
      [autumn - 1, 39600], [autumn, 36000], [spring - 1, 36000], [spring, 39600],
    ]);
    const feb = Date.UTC(2400, 1, 29) / 1000;
    check(tzif64([], 'STD0DST,59/0,J61/0'), [
      [feb-1,0],[feb,3600],[feb+2*86400-3601,3600],[feb+2*86400-3600,0],
    ]);
    check(tzif64([], 'EST5EDT,0/0,J365/25'), [[jan,-14400],[jan+18000,-14400]]);
  } finally { rmSync(dir, {recursive:true, force:true}); }
});

test('both decoders reject truncated TZif sections and malformed fields', () => {
  const valid = tzif64([0n, 123n], 'UTC0');
  const secondHeader = 44 + 12 + 4;
  const transitions = secondHeader + 44;
  const indices = transitions + 16;
  const types = indices + 2;
  const names = types + 12;
  const changed = edit => { const b = Buffer.from(valid); edit(b); return b; };
  const indicators = (standard, universal) => {
    const file = Buffer.concat([valid.subarray(0, names + 4), Buffer.from([...standard, ...universal]), valid.subarray(names + 4)]);
    file.writeInt32BE(standard.length, secondHeader + 24);
    file.writeInt32BE(universal.length, secondHeader + 20);
    return file;
  };
  assert.equal(zoneFromTZif(indicators([0, 1], [0, 1]))(0), 3600);
  const invalid = [
    ...Array.from({ length: valid.length }, (_, i) => valid.subarray(0, i)),
    changed(b => { b[secondHeader + 4] = 50; }),
    changed(b => { b.writeInt32BE(0x7fffffff, secondHeader + 32); }),
    changed(b => { b[indices] = 2; }),
    changed(b => { b.writeBigInt64BE(0n, transitions + 8); }),
    changed(b => { b[types + 4] = 2; }),
    changed(b => { b[types + 5] = 4; }),
    changed(b => { b.writeInt32BE(-2147483648, types); }),
    changed(b => { b[names + 3] = 65; }),
    indicators([2, 1], []), indicators([0, 1], [1, 1]), indicators([], [0, 1]),
    ...['<A>0', '<A_B>0', 'ABC25', 'UTC0DST,J0,J365', 'UTC0DST,M2.6.1,J365',
      'UTC0DST,366,0', 'UTC0DST,0/168,365', 'UTC0DST,0/12:60,365'].map(tail => tzif64([], tail)),
  ];
  const dir = mkdtempSync(join(tmpdir(), 'celestine-time-'));
  try {
    const calls = invalid.map((bytes, i) => {
      assert.throws(() => zoneFromTZif(bytes), 'input ' + i);
      const path = join(dir, String(i));
      writeFileSync(path, bytes);
      return 'offset ' + path + ' 0';
    });
    assert.deepEqual(native(calls), calls.map(() => 'invalid'));
  } finally { rmSync(dir, {recursive:true, force:true}); }
});
