import assert from 'node:assert/strict';
import test from 'node:test';
import { execFileSync } from 'node:child_process';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
import { prepareProgression } from 'celestine/progressions';
import { readFileSync } from 'node:fs';
import { findProgressedAngleIngresses, findProgressedAngleAspectTimes } from 'celestine/events';
const rows = JSON.parse(
  readFileSync(new URL('../test/progressions/angle_swiss.json', import.meta.url)),
);
test('progressed axes follow Swiss geometric directions on both clocks', () => {
  const cwd = fileURLToPath(new URL('../..', import.meta.url));
  const exe = 'ocaml/bench/progressed_angle_bench.exe';
  execFileSync('dune', ['build', exe], { cwd });
  const input =
    rows
      .map((q) =>
        [
          'fixture',
          q.method,
          q.angleMethod,
          q.axis,
          q.latitude,
          q.longitude,
          q.birth,
          q.start,
          q.end,
          ...(q.aspect ?? []),
        ].join(' '),
      )
      .join('\n') + '\n';
  const lines = execFileSync(cwd + '/_build/default/' + exe, {
    cwd,
    input,
    encoding: 'utf8',
  }).split('\n');
  for (const [row, q] of rows.entries()) {
    const native = lines[row].trim().split(/\s+/).filter(Boolean).map(Number);
    const chart = prepareProgression(q.birth, q, {
      method: q.method,
      angleMethod: q.angleMethod,
      bodies: [],
    });
    const delta = (x, y) => Math.abs(((x - y + 540) % 360) - 180) * 3600;
    const run = (start, end) =>
      q.aspect
        ? findProgressedAngleAspectTimes(
            q.method,
            q.birth,
            { ...q, natalLongitude: q.aspect[0], aspect: q.aspect[1] },
            { start, end },
          )
        : findProgressedAngleIngresses(q.method, q.birth, q, { start, end });
    const hits = run(q.start, q.end);
    const id = [q.axis, q.angleMethod, q.aspect].join(' ');
    const cjs = createRequire(import.meta.url)('celestine/events');
    const window = { start: q.start, end: q.end };
    assert.deepEqual(
      q.aspect
        ? cjs.findProgressedAngleAspectTimes(
            q.method,
            q.birth,
            { ...q, natalLongitude: q.aspect[0], aspect: q.aspect[1] },
            window,
          )
        : cjs.findProgressedAngleIngresses(q.method, q.birth, q, window),
      hits,
    );
    assert.equal(hits.length, q.hits.length, id);
    assert.equal(native.length, hits.length * 4);
    let targetMax = 0,
      symbolicMax = 0,
      rootArcsec = 0,
      swissArcsec = 0;
    for (const [i, p] of hits.entries()) {
      const [target, symbolic, retro, level] = q.hits[i];
      const [t, tt, r, sign] = native.slice(i * 4, i * 4 + 4);
      assert.ok(
        Math.abs(t - p.targetUT) * 86400 < 0.03 && Math.abs(tt - p.symbolicTT) * 86400 < 0.0001,
        id + ' native parity',
      );
      assert.deepEqual([!!r, sign], [p.retrograde, p.sign ?? -1]);
      rootArcsec = Math.max(rootArcsec, delta(chart(p.targetUT).angles[q.axis], level));
      swissArcsec = Math.max(swissArcsec, delta(chart(target).angles[q.axis], level));
      targetMax = Math.max(targetMax, 86400 * Math.abs(p.targetUT - target));
      symbolicMax = Math.max(symbolicMax, 86400 * Math.abs(p.symbolicTT - symbolic));
      assert.equal(p.retrograde, retro, id);
      if (!q.aspect) assert.equal(p.sign, (level / 30 + (retro ? 11 : 0)) % 12, id);
    }
    if (process.env.ANGLE_AUDIT)
      console.log(id, hits.length, targetMax, symbolicMax, rootArcsec, swissArcsec);
    assert.ok(
      targetMax < (q.angleMethod === 'solar-arc' ? 991 : q.grazing ? 227 : 9),
      id + ' target seconds ' + targetMax,
    );
    assert.ok(
      symbolicMax < (q.angleMethod === 'solar-arc' ? 22 : q.grazing ? 0.63 : 0.026),
      id + ' symbolic seconds ' + symbolicMax,
    );
    assert.ok(swissArcsec < 0.113, id + ' Swiss angular error ' + swissArcsec);
    assert.ok(rootArcsec < 0.00034, id + ' root residual ' + rootArcsec);
    if (hits.length) {
      const split = hits[Math.floor(hits.length / 2)].targetUT;
      assert.deepEqual(
        run(q.start, split),
        hits.filter((p) => p.targetUT < split),
      );
      assert.deepEqual(
        run(split, q.end),
        hits.filter((p) => p.targetUT >= split),
      );
      assert.deepEqual(run(split, split), []);
    }
  }
});

test('natal epoch, tangency, misses and invalid input', async () => {
  const { houseAngles } = await import('celestine/houses');
  const birth = 2451545,
    site = { latitude: 78, longitude: 18 };
  for (const angleMethod of ['solar-arc', 'symbolic-time'])
    for (const axis of Object.keys(houseAngles(birth, site))) {
      const query = {
        ...site,
        axis,
        angleMethod,
        aspect: 'conjunction',
        natalLongitude: houseAngles(birth, site)[axis],
      };
      const run = (start, end) =>
        findProgressedAngleAspectTimes('Secondary', birth, query, { start, end });
      assert.equal(run(birth, birth + 1)[0].targetUT, birth);
      assert.deepEqual(run(birth - 1, birth), []);
    }
  const at = (t) => houseAngles(t, site).ascendant;
  let seed = birth;
  for (let i = 1; i <= 360; i++) if (at(birth + i / 360) > at(seed)) seed = birth + i / 360;
  let lo = seed - 1 / 360,
    hi = seed + 1 / 360;
  for (let i = 0; i < 60; i++) {
    const l = lo + (hi - lo) / 3,
      r = hi - (hi - lo) / 3;
    if (at(l) < at(r)) lo = l;
    else hi = r;
  }
  const peak = at((lo + hi) / 2);
  const q = {
    ...site,
    axis: 'ascendant',
    angleMethod: 'symbolic-time',
    aspect: 0,
    natalLongitude: peak,
  };
  const run = (q) =>
    findProgressedAngleAspectTimes('Secondary', birth, q, { start: birth, end: birth + 365.25 });
  assert.equal(run(q).length, 1);
  assert.deepEqual(run({ ...q, natalLongitude: peak + 1e-8 }), []);
  const pair = run({ ...q, natalLongitude: peak - 1e-8 });
  assert.deepEqual(
    pair.map((p) => p.retrograde),
    [false, true],
  );
  assert.ok((pair[1].symbolicTT - pair[0].symbolicTT) * 86400 < 1);
  for (const bad of [
    { latitude: 90 },
    { latitude: NaN },
    { longitude: 181 },
    { axis: 'ASC' },
    { angleMethod: 'other' },
    { natalLongitude: Infinity },
    { aspect: 181 },
  ])
    assert.throws(() => run({ ...q, ...bad }));
});

test('ecliptic coincident with horizon has no isolated ASC longitude; the MC remains defined', async () => {
  const { greenwichMeanSiderealTime, toTT } = await import('celestine/time');
  const birth = 2451545;
  const t = (toTT(birth) - 2451545) / 36525;
  const eps = (84381.448 + t * (-46.815 + t * (-0.00059 + t * 0.001813))) / 3600;
  const site = { latitude: 90 - eps, longitude: 270 - greenwichMeanSiderealTime(birth) };
  const window = { start: birth - 0.01, end: birth + 0.01 };
  const query = {
    ...site,
    angleMethod: 'symbolic-time',
    axis: 'ascendant',
    natalLongitude: 45,
    aspect: 0,
  };
  assert.deepEqual(findProgressedAngleAspectTimes('Secondary', birth, query, window), []);
  for (const angleMethod of ['solar-arc', 'symbolic-time']) {
    const hits = findProgressedAngleAspectTimes(
      'Secondary',
      birth,
      { ...query, axis: 'midheaven', natalLongitude: 270, angleMethod },
      window,
    );
    assert.equal(hits.length, 1);
    assert.equal(hits[0].targetUT, birth);
  }
});

test('just outside the polar circle every ingress is forward', () => {
  const birth = 2451545;
  const hits = findProgressedAngleIngresses(
    'Secondary',
    birth,
    { latitude: 66.5607, longitude: 18, axis: 'ascendant', angleMethod: 'symbolic-time' },
    { start: birth, end: birth + 365.25 },
  );
  assert.equal(new Set(hits.map((p) => p.sign)).size, 12);
  assert.ok(hits.every((p) => !p.retrograde));
  hits.slice(1).forEach((p, i) => assert.equal(p.sign, (hits[i].sign + 1) % 12));
});

test('southern DSC separates the natal frame and solar displacement on the target clock', async () => {
  const { houseAngles } = await import('celestine/houses');
  const { getSunPosition } = await import('celestine/ephemeris');
  const { toTT } = await import('celestine/time');
  const ref = JSON.parse(
    readFileSync(new URL('../test/progressions/solar_arc_swiss.json', import.meta.url)),
  );
  const query = {
    latitude: ref.latitude,
    longitude: ref.longitude,
    axis: 'descendant',
    angleMethod: 'solar-arc',
  };
  const birth = ref.birth.ut;
  const dsc = houseAngles(birth, query).descendant;
  const natalError = (dsc - ref.swissDSC) * 3600;
  assert.ok(Math.abs(dsc - ref.swissDSCAtModelFrame) * 3600 < 1e-6);
  assert.ok(Math.abs(natalError) < 0.017);
  const natalSun = getSunPosition(toTT(birth)).longitude;
  const hits = findProgressedAngleIngresses('Minor', birth, query, {
    start: birth,
    end: birth + 85 * 365.25,
  });
  assert.equal(hits.length, ref.crossings.length);
  for (const [i, crossing] of ref.crossings.entries()) {
    const sun = getSunPosition(toTT(crossing.ut));
    const displacementError = (model) =>
      (sun.longitude - crossing[model] - (natalSun - ref.birth[model])) * 3600;
    const solarError = displacementError('swiss');
    assert.ok(Math.abs(solarError) < 0.022);
    assert.ok(Math.abs(displacementError('de440')) < 0.033);
    const targetSeconds = (hits[i].targetUT - crossing.target) * 86400;
    const predicted = (-(natalError + solarError) * 24 * 365.25) / sun.longitudeSpeed;
    assert.equal(hits[i].sign, crossing.sign);
    assert.ok(Math.abs(targetSeconds - predicted) < 0.02);
    assert.ok(Math.abs(targetSeconds) < [291, 83, 48][i]);
  }
});

test('solar revolutions across the model boundaries match a bracketed longitude search', async () => {
  const { getSunPosition } = await import('celestine/ephemeris');
  const { houseAngles } = await import('celestine/houses');
  const { toTT } = await import('celestine/time');
  const longitude = (ut) => getSunPosition(toTT(ut), { includeSpeed: false }).longitude;
  const wrap = (x) => ((x % 360) + 360) % 360;
  for (const [i, birth] of [2378497, 2407738.19, 2459174.73, 2524594].entries()) {
    const site = { latitude: -73 + 47 * i, longitude: 157 - 83 * i };
    const axis = ['descendant', 'midheaven', 'ascendant', 'imumCoeli'][i];
    const query = { ...site, axis, angleMethod: 'solar-arc' };
    const offset = houseAngles(birth, site)[axis] - longitude(birth);
    const at = (ut) => wrap(offset + longitude(ut));
    const target = (ut) => birth + 365.25 * (ut - birth);
    const start = birth - 370,
      end = birth + 370;
    const run = (start, end) =>
      findProgressedAngleIngresses('Secondary', birth, query, { start, end });
    const hits = run(target(start), target(end));
    let count = 0;
    for (let lo = start; lo < end; lo += 5) {
      let left = lo,
        right = lo + 5;
      const sign = Math.floor(at(right) / 30);
      if (Math.floor(at(left) / 30) === sign) continue;
      while (true) {
        const mid = left + (right - left) / 2;
        if (mid === left || mid === right) break;
        if (Math.floor(at(mid) / 30) === sign) right = mid;
        else left = mid;
      }
      const hit = hits[count++];
      assert.equal(hit.sign, sign);
      assert.ok(Math.abs(hit.targetUT - target(right)) * 86400 < 0.06);
    }
    assert.equal(hits.length, count);
    for (const hit of [hits[0], hits.at(-1)])
      assert.deepEqual(run(hit.targetUT, hit.targetUT + 1), [hit]);
  }
});
