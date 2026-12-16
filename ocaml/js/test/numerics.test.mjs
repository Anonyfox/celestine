import assert from 'node:assert/strict';
import { test } from 'node:test';
import { horner, normDeg, signedDeg, sinCosMultiples } from '../dist/numerics.js';

const congruent = (x, y) => {
  const q = (x - y) / 360;
  return Math.abs(q - Math.round(q)) <= 1e-9 * Math.max(1, Math.abs(q));
};

test('normDeg and signedDeg: range and congruence (Spec.Numerics.normDeg_of_rem)', () => {
  const edges = [0, -0, 360, -360, 720, -1e-300, -5e-324, -1e-15, 1e15, -1e15, 180, -180];
  let s = 0x5eed;
  const rand = () => {
    s = (Math.imul(s, 1664525) + 1013904223) >>> 0;
    return s / 4294967296;
  };
  const xs = edges.concat(
    Array.from({ length: 200000 }, () => (rand() * 2 - 1) * 10 ** Math.floor(rand() * 12)),
  );
  for (const x of xs) {
    const y = normDeg(x);
    assert.ok(y >= 0 && y < 360 && congruent(x, y), `normDeg(${x}) = ${y}`);
    const d = signedDeg(x);
    assert.ok(d >= -180 && d < 180 && congruent(x, d), `signedDeg(${x}) = ${d}`);
  }
  assert.ok(Number.isNaN(normDeg(Number.NaN)));
});

test('horner equals the power sum (Spec.Numerics.horner_eq)', () => {
  const c = [1.5, -2, 0.25, 3e-3, -7e-6];
  for (const t of [0, 1, -1, 0.3, 2.5, -4]) {
    const direct = c.reduce((a, ci, i) => a + ci * t ** i, 0);
    assert.ok(Math.abs(horner(c, t) - direct) <= 1e-12 * Math.max(1, Math.abs(direct)));
  }
});

test('sinCosMultiples matches Math.sin/cos (Spec.Numerics.sinCosMul_eq)', () => {
  const n = 64;
  const sn = new Float64Array(n);
  const cs = new Float64Array(n);
  let worst = 0;
  for (let i = 0; i < 10000; i++) {
    const x = i * 0.000628318 - 3.14159;
    sinCosMultiples(Math.sin(x), Math.cos(x), n, sn, cs);
    for (let k = 0; k < n; k++) {
      worst = Math.max(worst, Math.abs(sn[k] - Math.sin(k * x)), Math.abs(cs[k] - Math.cos(k * x)));
    }
  }
  assert.ok(worst < 1e-13, `worst ${worst}`);
});
