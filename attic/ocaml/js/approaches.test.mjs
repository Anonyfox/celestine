import assert from 'node:assert/strict';
import test from 'node:test';
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { angularSeparation, observeBody } from 'celestine/ephemeris';
import { findClosestApproaches, findLunarOccultations } from 'celestine/events';
import { toUT } from 'celestine/time';

const cases = JSON.parse(readFileSync(new URL('../test/approaches/de440.json', import.meta.url)));
const reader = fileURLToPath(
  new URL('../../_build/default/ocaml/test/ephemeris_reader.exe', import.meta.url),
);
const siteOf = (c) => (c.site ? { latitude: c.site[0], longitude: c.site[1] } : undefined);
const seconds = 86400;

for (const c of cases)
  test('Independent apparent-pair geometry and timing: ' + c.name, () => {
    const site = siteOf(c);
    for (const op of ['closest', 'contacts']) {
      if (op === 'contacts' && (!site || c.bodies[0] !== 'Moon')) continue;
      const expected = c.events.filter(([kind, , , , , overlap]) =>
        op === 'closest' ? kind === 'closest' : kind !== 'closest' || overlap,
      );
      const js =
        op === 'closest'
          ? findClosestApproaches(...c.bodies, c.start, c.end, site)
          : findLunarOccultations(c.bodies[1], site, c.start, c.end);
      const input =
        ['pair', op, ...c.bodies, ...(c.site ?? ['-', '-']), c.start, c.end].join(' ') + '\n';
      const raw = execFileSync(reader, { input, encoding: 'utf8' }).trim();
      const native = raw ? raw.split('\n').map((line) => line.split(' ')) : [];
      assert.deepEqual(
        js.map((e) => e.kind ?? 'closest'),
        expected.map((e) => e[0]),
      );
      assert.deepEqual(
        native.map((e) => e[0]),
        expected.map((e) => e[0]),
      );
      for (const [i, [kind, tt, separation, altitude, ut]] of expected.entries()) {
        const e = js[i],
          n = native[i];
        const limit =
          c.name === 'triple-conjunction'
            ? [3.5, 2.2, 1.3][i]
            : c.bodies[0] === 'Jupiter'
              ? 2.2
              : c.bodies[1] === 'Sun'
                ? 1.2
                : c.name === 'grazing-limb'
                  ? 1.05
                  : c.name === 'year-of-mars'
                    ? 0.5
                    : 0.06;
        assert.ok(Math.abs(e.jd - tt) * seconds < limit, kind + ' TT');
        assert.ok(Math.abs(e.jdUT - ut) * seconds < limit + 0.09, kind + ' UT');
        assert.equal(e.jdUT, toUT(e.jd));
        assert.ok(
          Math.abs(angularSeparation(...c.bodies, tt, site) - separation) * 3600 <
            (c.bodies[1] === 'Sun' ? 0.45 : 0.15),
        );
        assert.ok(Math.abs(e.separation - angularSeparation(...c.bodies, e.jd, site)) < 1e-10);
        assert.ok(Math.abs(+n[1] - e.jd) * seconds < 0.02);
        assert.ok(Math.abs(+n[2] - e.jdUT) * seconds < 0.02);
        assert.ok(Math.abs(+n[3] - e.separation) * 3600 < 0.01);
        if (op === 'contacts') {
          assert.equal(Math.sign(e.altitude), Math.sign(altitude));
          assert.ok(Math.abs(e.altitude - +n[4]) < 0.0001);
        }
      }
    }
  });

test('half-open windows own each individual contact and closest instant exactly once', () => {
  const c = cases[0],
    site = siteOf(c);
  for (const query of [
    (a, b) => findClosestApproaches(...c.bodies, a, b, site),
    (a, b) => findLunarOccultations('Mars', site, a, b),
  ]) {
    const all = query(c.start, c.end);
    for (const { jd } of all) {
      const left = query(c.start, jd),
        right = query(jd, c.end);
      assert.equal(right[0]?.jd, jd);
      assert.deepEqual([...left, ...right], all);
      assert.deepEqual(query(jd, jd), []);
    }
  }
});

test('a spherical lunar limb tangent produces one contact between a miss and two roots', () => {
  const c = cases[0];
  // Independently minimize the limb gap from public geometry and bisect site latitude.
  function gap(latitude, internal) {
    const site = { latitude, longitude: 0 };
    function residual(t) {
      const semidiameter = (body, km) =>
        (Math.asin(km / 149597870.7 / observeBody(body, t, site).distance) * 180) / Math.PI;
      const moon = semidiameter('Moon', 1737.4),
        mars = semidiameter('Mars', 3389.5);
      return angularSeparation('Moon', 'Mars', t, site) - (internal ? moon - mars : moon + mars);
    }
    let a = 2459921.73,
      b = 2459921.77;
    for (let i = 0; i < 38; i++) {
      const x = a + (b - a) / 3,
        y = b - (b - a) / 3;
      if (residual(x) < residual(y)) b = y;
      else a = x;
    }
    return residual((a + b) / 2);
  }
  for (const prefix of ['external', 'internal']) {
    let a = 30,
      b = 34;
    for (let i = 0; i < 38; i++) {
      const m = (a + b) / 2;
      if (gap(m, prefix === 'internal') > 0) a = m;
      else b = m;
    }
    const search = (latitude) =>
      findLunarOccultations('Mars', { latitude, longitude: 0 }, c.start, c.end)
        .map((e) => e.kind)
        .filter((kind) => kind.startsWith(prefix));
    const input = ['pair','contacts','Moon','Mars',(a+b)/2,0,c.start,c.end].join(' ') + '\n';
    const kinds = execFileSync(reader,{input,encoding:'utf8'}).trim().split('\n')
      .map(row=>row.split(' ')[0]).filter(kind=>kind.startsWith(prefix));
    assert.deepEqual(kinds,[prefix+'Graze']);
    assert.deepEqual(search(a - 0.00001), []);
    assert.deepEqual(search((a + b) / 2), [prefix + 'Graze']);
    assert.deepEqual(search(b + 0.00001), [prefix + 'Ingress', prefix + 'Egress']);
  }
});

test('physical bodies, observer input and intervals are validated', () => {
  const c = cases[0],
    site = siteOf(c);
  assert.equal(angularSeparation('Moon', 'Moon', c.start, site), 0);
  for (const invalid of [NaN, Infinity, -Infinity]) {
    assert.throws(() => angularSeparation('Moon', 'Mars', invalid));
    assert.throws(() => angularSeparation('Moon', 'Mars', 2451545, {latitude: 0, longitude: 0, elevation: invalid}));
  }
  assert.throws(() => findClosestApproaches('Moon', 'Moon', c.start, c.end));
  assert.throws(() => findClosestApproaches('Moon', 'NorthNode', c.start, c.end));
  assert.throws(() => findLunarOccultations('Moon', site, c.start, c.end));
  assert.throws(() => findLunarOccultations('Mars', site, c.end, c.start));
  assert.throws(() => angularSeparation('Moon', 'Mars', c.start, { latitude: 91, longitude: 0 }));
});

test('the three slow outer-planet minima are stationary on the public trajectory', () => {
  const c = cases.find((c) => c.name === 'triple-conjunction');
  const h = 1 / 1440,
    angle = (t) => angularSeparation(...c.bodies, t);
  for (const { jd } of findClosestApproaches(...c.bodies, c.start, c.end)) {
    const l = angle(jd - h),
      m = angle(jd),
      r = angle(jd + h);
    assert.ok(l > m && r > m);
    assert.ok(Math.abs((0.5 * h * (l - r)) / (l + r - 2 * m)) * seconds < 0.02);
  }
});

test('both equinoxes describe the same deflected giant-planet separation', async () => {
  const { getPosition } = await import('celestine/ephemeris');
  // Include the near-Sun catalogue epoch, both blend intervals and both legacy orbits.
  for (const tt of [2378000, 2378300, 2453955, 2524800, 2525100]) {
    const rotations = ['Jupiter', 'Saturn'].map(body => {
      const mean = getPosition(body, tt);
      const apparent = getPosition(body, tt, { includeNutation: true });
      assert.ok(Math.abs(mean.latitude - apparent.latitude) < 1e-12);
      assert.equal(mean.distance, apparent.distance);
      return (apparent.longitude - mean.longitude + 540) % 360 - 180;
    });
    assert.ok(Math.abs(rotations[0] - rotations[1]) < 2e-10);
  }
});
