import assert from 'node:assert/strict';
import test from 'node:test';
import { state } from '../../_build/default/ocaml/js/generated/node_modules/celestine/barycentric.js';
import { get } from '../../_build/default/ocaml/js/generated/node_modules/celestine/immutable_table.js';

// Use the same independent, directly differentiated Fourier oracle as the native suite.
import { direct } from '../../_build/default/ocaml/test/barycentric_accuracy/generated/ocaml/test/barycentric_accuracy/accuracy.js';

const millennium = 365250;
const epoch = 2451545;
const dates = Array.from(
  { length: 2049 },
  (_, i) => epoch + ((0.412 * i) / 2048 - 0.206) * millennium,
);
for (let i = 0; i <= 4; i++) {
  for (const offset of [-1e-8, 0, 1e-8])
    dates.push(epoch + (i / 2 - 1) * 0.201 * millennium + offset);
}

test('complete barycentric states agree with the retained VSOP87E series on both sides of the fit', async () => {
  for (const body of ['barycentric_earth', 'venus', 'mars', 'saturn']) {
    const { orders } = await import(
      '../../_build/default/ocaml/js/generated/node_modules/celestine/' + body + '_series.js'
    );
    const full = get(get(orders).full);
    for (const jd of dates) {
      const expected = direct(full, (jd - epoch) / millennium);
      const all = state(true, orders, jd),
        pv = state(false, orders, jd);
      for (const [j, key] of ['p', 'v', 'a'].entries()) {
        for (const [i, axis] of ['x', 'y', 'z'].entries()) {
          const error = Math.abs(expected[j][i] - all[key][axis]);
          assert.ok(
            error <= [2e-13, 9e-15, 3.8e-16][j],
            body + ' ' + key + '.' + axis + ' at TT ' + jd + ': ' + error,
          );
          assert.equal(pv[key][axis], key === 'a' ? 0 : all[key][axis]);
        }
      }
    }
  }
});

test('solar bending differentiates both moving vectors on either side of the clamp', async () => {
  const { deflect } = await import(
    '../../_build/default/ocaml/js/generated/node_modules/celestine/barycentric.js'
  );
  const e = { x: 1, y: 0, z: 0 };
  const de = { x: 0.0002, y: 0.017, z: -0.0001 };
  const dr = { x: 0.003, y: -0.009, z: 0.0007 };
  const shift = (p, v, t) => ({ x: p.x + t * v.x, y: p.y + t * v.y, z: p.z + t * v.z });
  // The clamp activates below a transverse displacement of about 0.0071 AU here.
  // Keep the entire stencil on one smooth branch.
  for (const y of [0, -0.004, 0.006, -0.01, 0.03, 1]) {
    const r = { x: -6, y, z: 0.0001 };
    const [bent, rate] = deflect(r, e, [dr, de]);
    const sample = t => deflect(shift(r, dr, t), shift(e, de, t), undefined)[0];
    assert.deepEqual(bent, sample(0));
    const h = 0.001;
    // OrbitKernel.symmetric_check cancels the cubic and fifth-order terms.
    const [a, b, c, d, f, g] = [-3 * h, -2 * h, -h, h, 2 * h, 3 * h].map(sample);
    for (const k of ['x', 'y', 'z']) {
      const expected = (45 * (d[k] - c[k]) - 9 * (f[k] - b[k]) + (g[k] - a[k])) / (60 * h);
      assert.ok(Math.abs(rate[k] - expected) < 3e-12, [y, k, rate[k], expected].join(' '));
    }
  }
});
