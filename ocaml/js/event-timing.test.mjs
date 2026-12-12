import test from 'node:test';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { getPosition } from 'celestine/ephemeris';
import { findCrossings, findAspectTimes, findAspectPasses } from 'celestine/events';
const window = { start: 2460380, end: 2460450 };
const q = { moving: 'Mercury', target: { longitude: 24 }, aspect: 'conjunction' };
test('three Mercury passes, grouped by actual orb continuity', () => {
  const hits = findAspectTimes(q, window);
  assert.deepEqual(
    hits.map((h) => h.retrograde),
    [false, true, false],
  );
  for (const [i, [a, b]] of [
    [2460394, 2460398],
    [2460410, 2460414],
    [2460438, 2460442],
  ].entries())
    assert.ok(hits[i].jd > a && hits[i].jd < b);
  for (const [orb, counts] of [
    [0, [1, 1, 1]],
    [1, [1, 1, 1]],
    [9, [3]],
  ]) {
    const passes = findAspectPasses([{ ...q, orb }], window);
    assert.deepEqual(
      passes.map((p) => p.exact.length),
      counts,
    );
  }
  const split = hits[1].jd;
  assert.equal(findAspectTimes(q, { ...window, end: split }).length, 1);
  assert.equal(findAspectTimes(q, { ...window, start: split }).length, 2);
  assert.deepEqual(findAspectTimes(q, { start: split, end: split }), []);
  assert.deepEqual(
    findAspectTimes({ ...q, target: { longitude: 27.3 } }, { start: 2460400, end: 2460405 }),
    [],
  );
});
test('moving and fixed targets, both orientations, wrap and non-isolated self aspects', () => {
  const t = 2460379.5,
    p = getPosition('Mercury', t);
  assert.equal(findAspectTimes({ ...q, target: p }, { start: t, end: t + 1 })[0].jd, t);
  assert.equal(findAspectTimes({ ...q, target: { longitude: 0 } }, window).length, 0);
  assert.equal(
    findAspectTimes({ ...q, target: { longitude: 0 } }, { start: t - 2, end: t + 4 }).length,
    1,
  );
  assert.deepEqual(findAspectTimes({ ...q, target: 'Mercury' }, window), []);
  const hits = findAspectTimes({ moving: 'Moon', target: 'Sun', aspect: 'square' }, window);
  assert.ok(hits.length >= 4);
  for (const h of hits)
    assert.ok(
      Math.abs(
        Math.cos(
          ((getPosition('Moon', h.jd).longitude - getPosition('Sun', h.jd).longitude) * Math.PI) /
            180,
        ),
      ) < 1e-8,
    );
});
test('passes resolve the existing independent Horizons longitude samples', () => {
  const refs = JSON.parse(
    readFileSync(
      new URL('../../src/events/__fixtures__/horizons-transit-passes.json', import.meta.url),
    ),
  );
  const budgets = JSON.parse(readFileSync(new URL('../../budgets.json', import.meta.url)));
  for (const r of refs) {
    const query = {
      moving: r.body,
      target: { longitude: r.natalLongitude },
      aspect: r.aspectAngle,
      orb: r.orb,
    };
    const passes = findAspectPasses([query], { start: r.startJD, end: r.endJD })
      .filter((p) => p.exact.length)
      .slice(0, 3);
    const times = passes.flatMap((p) => [p.start, ...p.exact.map((e) => e.jd), p.end]);
    assert.equal(times.length, r.samples.length);
    let secs = 0,
      arc = 0;
    for (const [i, s] of r.samples.entries()) {
      const at = getPosition(r.body, s.jd),
        atTrue = getPosition(r.body, s.jd, { includeNutation: true });
      const offset = ((s.longitude - atTrue.longitude + 540) % 360) - 180;
      arc = Math.max(arc, Math.abs(offset) * 3600);
      secs = Math.max(secs, Math.abs(times[i] - s.jd) * 86400);
      assert.ok(
        Math.abs(times[i] - s.jd) * Math.abs(at.longitudeSpeed) * 3600 <
          2 * budgets.precision[r.body].lonArcsec,
      );
    }
    assert.ok(arc < budgets.precision[r.body].lonArcsec);
    console.log(r.body, 'reference longitude arcsec / timing shift from main seconds', arc, secs);
  }
});
test('retrograde shadows are observed crossings and clip independently', async () => {
  const { findRetrogradePeriods } = await import('celestine/events');
  const [p] = findRetrogradePeriods('Mercury', window);
  assert.ok(p.shadowStart < p.begins.jd && p.ends.jd < p.shadowEnd);
  assert.ok(Math.abs(getPosition('Mercury', p.shadowStart).longitude - p.ends.target) < 1e-7);
  assert.ok(Math.abs(getPosition('Mercury', p.shadowEnd).longitude - p.begins.target) < 1e-7);
  const [clip] = findRetrogradePeriods('Mercury', { start: p.begins.jd - 1, end: p.ends.jd + 1 });
  assert.equal(clip.shadowStart, undefined);
  assert.equal(clip.shadowEnd, undefined);
});
test('fixed house ingresses use the chart cusp convention', async () => {
  const { findHouseIngresses } = await import('celestine/events');
  const { housesFromSidereal, getHousePosition } = await import('celestine/houses');
  for (const lat of [40, 75, -75]) {
    const d = housesFromSidereal(270, lat, 23.4, 'equal');
    const hits = findHouseIngresses('Moon', d, { start: 2460380, end: 2460410 });
    assert.ok(hits.length >= 12);
    for (const { at, fromHouse, toHouse } of hits) {
      assert.equal(getHousePosition(d, getPosition('Moon', at.jd - 0.0001).longitude), fromHouse);
      assert.equal(getHousePosition(d, getPosition('Moon', at.jd + 0.0001).longitude), toHouse);
    }
  }
});
test('non-exact windows, empty intervals and validation', () => {
  const short = { start: 2460394, end: 2460394.1 };
  const [p] = findAspectPasses([{ ...q, orb: 3 }], short);
  assert.deepEqual([p.start, p.end, p.exact.length], [short.start, short.end, 0]);
  assert.throws(() => findAspectTimes({ ...q, aspect: 181 }, window));
  assert.throws(() => findAspectPasses([{ ...q, orb: -1 }], window));
  assert.throws(() => findAspectTimes(q, { start: 2, end: 1 }));
  assert.deepEqual(findAspectPasses([], { start: 1, end: 1 }), []);
});
test('moving event times and complete shadows against independently refined Horizons epochs', async () => {
  const read = (name) =>
    JSON.parse(
      readFileSync(new URL('../../src/events/__fixtures__/' + name + '.json', import.meta.url)),
    );
  let count = 0,
    maxSeconds = 0,
    maxNative = 0,
    parity = 0,
    worst = '';
  const rows = read('horizons-events')
    .filter((r) => r.kind === 'phase' || r.kind === 'aspect')
    .flatMap((r) =>
      r.jdMean !== undefined && r.fixed !== undefined
        ? [r, { ...r, jd: r.jdMean, frame: 'mean' }]
        : [r],
    );
  const root = fileURLToPath(new URL('../..', import.meta.url));
  const requests = rows.map((r) =>
    [
      'aspect',
      r.body,
      r.targetBody ?? r.fixed,
      Math.min(r.angle % 360, 360 - (r.angle % 360)),
      r.jd - 0.05,
      r.jd + 0.05,
      r.frame === 'true',
    ].join(' '),
  );
  const native = execFileSync(root + '/_build/default/ocaml/test/ephemeris_reader.exe', [], {
    input: requests.join('\n') + '\n',
    encoding: 'utf8',
  })
    .trim()
    .split('\n')
    .map(Number);
  for (const r of rows) {
    const angle = r.angle % 360;
    const h = findAspectTimes(
      {
        moving: r.body,
        target: r.targetBody ?? { longitude: r.fixed },
        aspect: Math.min(angle, 360 - angle),
      },
      { start: r.jd - 0.05, end: r.jd + 0.05, includeNutation: r.frame === 'true' },
    );
    assert.equal(h.length, 1);
    const seconds = Math.abs(h[0].jd - r.jd) * 86400;
    const limit =
      r.kind === 'phase' ? 17 : { Moon: 10, Sun: 20, Mercury: 60, Mars: 75, Jupiter: 410 }[r.body];
    assert.ok(seconds < limit, r.body + ' timing ' + seconds);
    if (seconds > maxSeconds) worst = r.body + ' / ' + (r.targetBody ?? r.fixed);
    maxSeconds = Math.max(maxSeconds, seconds);
    const n = native[count++];
    assert.ok(Math.abs(n - r.jd) * 86400 < limit);
    maxNative = Math.max(maxNative, Math.abs(n - r.jd) * 86400);
    parity = Math.max(parity, Math.abs(n - h[0].jd) * 86400);
  }
  assert.equal(count, 122);
  assert.ok(Math.max(maxSeconds, maxNative) < 55);
  assert.ok(parity <= 0.001, `Native/JS disagreement of ${parity} seconds`);
  console.log(
    'Horizons aspect and phase roots',
    count,
    'worst',
    worst,
    'JS/native seconds',
    maxSeconds,
    maxNative,
    'platform delta seconds',
    parity,
  );
  const { findRetrogradePeriods } = await import('celestine/events');
  const limits = {
    Mercury: 0.8,
    Venus: 0.8,
    Mars: 0.6,
    Jupiter: 0.4,
    Saturn: 0.2,
    Uranus: 0.4,
    Neptune: 0.25,
    Pluto: 0.2,
  };
  let shadowSec = 0,
    shadowArc = 0;
  for (const r of read('horizons-shadows')) {
    const ps = findRetrogradePeriods(r.body, {
      start: r.pre.jd - 2,
      end: r.post.jd + 2,
      includeNutation: true,
    });
    const p = ps.find((p) => Math.abs(p.begins.jd - r.retro.jd) < 1);
    assert.ok(p);
    for (const [t, ref] of [
      [p.shadowStart, r.pre],
      [p.shadowEnd, r.post],
    ]) {
      const seconds = Math.abs(t - ref.jd) * 86400,
        arc = (seconds * Math.abs(ref.speed)) / 24;
      shadowSec = Math.max(shadowSec, seconds);
      shadowArc = Math.max(shadowArc, arc);
      assert.ok(arc < limits[r.body], r.body + ' shadow ' + arc);
    }
  }
  console.log('Horizons shadow crossings', 20, 'max seconds / arcseconds', shadowSec, shadowArc);
});
test('both crossings around a Mercury reversal inside a single coarse step', () => {
  let a = 2460401,
    b = 2460404;
  const lon = (t) => getPosition('Mercury', t).longitude;
  for (let i = 0; i < 50; i++) {
    const m = a + (b - a) / 3,
      n = b - (b - a) / 3;
    if (lon(m) < lon(n)) a = m;
    else b = n;
  }
  const t = (a + b) / 2,
    top = lon(t),
    w = { start: t - 0.2, end: t + 0.2 };
  const below = { ...q, target: { longitude: top - 0.00001 } };
  const h = findAspectTimes(below, w);
  assert.equal(h.length, 2);
  assert.ok(h[0].jd < t && h[1].jd > t);
  assert.deepEqual(findAspectTimes({ ...q, target: { longitude: top + 0.00001 } }, w), []);
});
test('the six independent Mercury reference hits survive a wide search and TT tiling', () => {
  const rows = JSON.parse(
    readFileSync(new URL('../../src/events/__fixtures__/horizons-events.json', import.meta.url)),
  );
  for (const key of ['triplePass', 'triplePassMoving']) {
    const refs = rows.filter((r) => r[key]),
      r = refs[0];
    const query = {
      moving: r.body,
      target: r.targetBody ?? { longitude: r.fixed },
      aspect: r.angle,
    };
    const interval = { start: refs[0].jd - 1, end: refs.at(-1).jd + 1, includeNutation: true };
    const hits = findAspectTimes(query, interval);
    assert.equal(hits.length, 3);
    for (const [i, h] of hits.entries()) assert.ok(Math.abs(h.jd - refs[i].jd) * 86400 < 60);
    for (const h of hits)
      assert.equal(
        findAspectTimes(query, { ...interval, end: h.jd }).length +
          findAspectTimes(query, { ...interval, start: h.jd }).length,
        3,
      );
  }
});

test('reported station epochs own the left edge only', async () => {
  const { findRetrogradePeriods: f } = await import('celestine/events');
  const [p] = f('Mercury', window);
  assert.equal(f('Mercury', { ...window, start: p.begins.jd }).length, 1);
  assert.equal(f('Mercury', { ...window, end: p.ends.jd }).length, 0);
  assert.equal(f('Mercury', { ...window, end:p.shadowEnd })[0].shadowEnd,undefined);
});
test('only events is public for timing, including CommonJS', async () => {
  assert.equal('transits' in (await import('celestine')), false);
  const { createRequire } = await import('node:module');
  assert.throws(() => createRequire(import.meta.url).resolve('celestine/transits'), {
    code: 'ERR_PACKAGE_PATH_NOT_EXPORTED',
  });
});

test('batched, mixed and repeated queries preserve individual results and input identities', () => {
  const moving = { moving: 'Moon', target: 'Sun', aspect: 123.75, orb: 2 };
  const fixed = { ...q, orb: 0.4 };
  const queries = [moving, fixed, moving];
  const all = findAspectPasses(queries, window);
  for (const [i, query] of queries.entries()) {
    const single = findAspectPasses([query], window);
    assert.ok(single.length);
    assert.deepEqual(
      all.filter((p) => p.queryIndex === i),
      single.map((p) => ({ ...p, queryIndex: i })),
    );
  }
});
test('a year of optimized scans agrees with independently sampled six-hour brackets', () => {
  const start = 2460310.5,
    end = start + 366;
  const principal = (x) => (((x % 360) + 540) % 360) - 180;
  for (const [moving, target] of [
    ['Moon', 'Sun'],
    ['Mercury', 'Moon'],
    ['Moon', 0],
    ['Mercury', 24],
    ['Venus', 90],
    ['Mars', 300],
    ['Jupiter', 50],
    ['Saturn', 345],
    ['Mercury', 'Venus'],
  ]) {
    const query = {
      moving,
      target: typeof target === 'string' ? target : { longitude: target },
      aspect: 0,
    };
    const predicted = findAspectTimes(query, { start, end });
    const difference = (t) =>
      principal(
        getPosition(moving, t, { includeSpeed: false }).longitude -
          (typeof target === 'string'
            ? getPosition(target, t, { includeSpeed: false }).longitude
            : target),
      );
    const brackets = [];
    let before = difference(start);
    for (let t = start + 0.25; t <= end; t += 0.25) {
      const after = difference(t);
      if (before * after < 0 && Math.abs(after - before) < 180) brackets.push([t - 0.25, t]);
      before = after;
    }
    assert.equal(predicted.length, brackets.length, JSON.stringify(query));
    for (const [i, [a, b]] of brackets.entries())
      assert.ok(predicted[i].jd >= a && predicted[i].jd <= b);
  }
});

test('browser event imports stay within their measured byte budgets', async () => {
  const { rewriteSizes } = await import('./size-event-timing.mjs');
  await rewriteSizes();
});

test('screened fixed longitudes retain block endpoints, both directions and both equinoxes', () => {
  const start = 2460310.625;
  for (const body of [
    'Sun',
    'NorthNode',
    'SouthNode',
    'Lilith',
    'TrueNorthNode',
    'TrueSouthNode',
    'TrueLilith',
  ]) {
    const block = body === 'Sun' ? 128 : 64;
    for (const includeNutation of [false, true]) {
      const options = { includeNutation };
      const t = start + block;
      const longitude = getPosition(body, t, options).longitude;
      for (const [a, b] of [
        [t, t],
        [start, t],
        [t, t + block],
        [start, t + block],
      ]) {
        const hits = findCrossings(body, [longitude], a, b, options);
        assert.equal(
          hits.filter((e) => Math.abs(e.jd - t) < 1e-8).length,
          1,
          body + ' at ' + t,
        );
      }
      assert.equal(
        findCrossings(body, [(longitude + 180) % 360], t, t, options).length,
        0,
      );
    }
  }
});

test('screened lunar reversals agree with a fine mesh and independent bisection', (t) => {
  let count = 0,
    maxSeconds = 0;
  const start = 2460310.625;
  const principal = (x) => (((x % 360) + 540) % 360) - 180;
  for (const body of ['TrueNorthNode', 'TrueSouthNode', 'TrueLilith']) {
    const longitude = (t) =>
      getPosition(body, t, { includeSpeed: false }).longitude;
    for (const target of [
      0,
      ...[0, 40, 130, 260].map((d) => longitude(start + d + 0.1234)),
    ]) {
      const expected = [];
      let previous = principal(longitude(start) - target);
      for (let t = start + 0.125; t <= start + 380; t += 0.125) {
        const value = principal(longitude(t) - target);
        if (previous < 0 !== value < 0 && Math.abs(value - previous) < 180) {
          let lo = t - 0.125,
            hi = t;
          while (true) {
            const mid = lo + (hi - lo) / 2;
            if (mid === lo || mid === hi) break;
            if (principal(longitude(mid) - target) < 0 === previous < 0)
              lo = mid;
            else hi = mid;
          }
          expected.push({ jd: lo, retrograde: value < previous });
        }
        previous = value;
      }
      const hits = findCrossings(body, [target], start, start + 380);
      assert.deepEqual(
        hits.map((e) => e.retrograde),
        expected.map((e) => e.retrograde),
      );
      for (let i = 0; i < hits.length; i++) {
        const seconds = Math.abs(hits[i].jd - expected[i].jd) * 86400;
        count++;
        maxSeconds = Math.max(maxSeconds, seconds);
        assert.ok(seconds < 0.0001);
      }
    }
  }
  t.diagnostic(
    count + ' lunar crossings, maximum difference ' + maxSeconds + ' seconds',
  );
});

test('fixed solar crossings on both targets retain Horizons timing in both equinoxes', () => {
  const rows = JSON.parse(
    readFileSync(
      new URL(
        '../../src/events/__fixtures__/horizons-events.json',
        import.meta.url,
      ),
    ),
  ).filter((r) => r.body === 'Sun' && ['season', 'ingress'].includes(r.kind));
  const queries = rows.flatMap((r) =>
    [false, true].map((nut) => ({
      nut,
      angle: r.angle,
      jd: nut ? r.jd : r.jdMean,
    })),
  );
  const input =
    queries
      .map((q) =>
        ['cross', 'Sun', q.angle, q.jd - 0.5, q.jd + 0.5, q.nut].join(' '),
      )
      .join('\n') + '\n';
  const reader = fileURLToPath(
    new URL(
      '../../_build/default/ocaml/test/ephemeris_reader.exe',
      import.meta.url,
    ),
  );
  const native = execFileSync(reader, { input, encoding: 'utf8' })
    .trim()
    .split('\n')
    .map(Number);
  assert.equal(queries.length, 112);
  for (const [i, q] of queries.entries()) {
    const hits = findCrossings('Sun', [q.angle], q.jd - 0.5, q.jd + 0.5, {
      includeNutation: q.nut,
    });
    assert.equal(hits.length, 1);
    assert.ok(Math.abs(hits[0].jd - native[i]) * 86400 < 0.00005);
    assert.ok(Math.abs(hits[0].jd - q.jd) * 86400 < (q.nut ? 3.057 : 2.667));
  }
});

test('solar inversion agrees with public longitudes and clipped boundary searches over 400 turns', () => {
  const levels = Array.from({ length: 12 }, (_, i) => 30 * i);
  const hits = findCrossings('Sun', levels, 2378497, 2524594);
  assert.equal(hits.length, 4800);
  for (const [i, { jd, target, retrograde }] of hits.entries()) {
    assert.equal(retrograde, false);
    assert.equal(target, levels[(i + 10) % 12]);
    const d = Math.abs(getPosition('Sun', jd).longitude - target);
    assert.ok(Math.min(d, 360 - d) < 3e-10);
    if (i % 97 === 0) {
      for (const [a, b] of [[jd, jd], [jd - 1, jd], [jd, jd + 1]]) {
        const clipped = findCrossings('Sun', [target], a, b);
        assert.equal(clipped.length, 1);
        assert.equal(clipped[0].jd, jd);
      }
    }
  }
  assert.deepEqual(findCrossings('Sun', [], 2378497, 2524594), []);
  const labels = findCrossings('Sun', [0, -360, 360, 0], 2451545, 2451910);
  assert.deepEqual(labels.map(e => e.target), [-360, 0, 360]);
  assert.ok(labels.every(e => e.jd === labels[0].jd));
});
