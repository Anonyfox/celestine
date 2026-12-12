// Fixed-point degrees provide an independent oracle for binary64 circle geometry.
// A forward step shorter than one grid tick checks instantaneous phase without
// overshooting exactness.
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import assert from 'node:assert/strict';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';
import { withMainBuild } from './main-build.mjs';
import * as rewrite from 'celestine/aspects';
const main = await withMainBuild(
  (dir) => import(pathToFileURL(join(dir, 'dist/aspects/index.js'))),
);
const scale = 2 ** 20,
  turn = 360 * scale;
function distance(a, b) {
  const r = Math.abs((a - b) % turn);
  return Math.min(r, turn - r);
}
const angles = { conjunction: 0, sextile: 60, square: 90, trine: 120, opposition: 180 };
const data = [];
for (const [kind, angle] of Object.entries(angles))
  for (const origin of [-720, 0, 90, 359, 720])
    for (const sign of [-1, 1])
      for (const offset of [-99, -1, 0, 1, 99, scale, 3 * scale])
        for (const speed of [-12, -1, 0, 1, 12]) {
          const l = origin * scale,
            r = l + sign * (angle * scale + offset);
          const sep = distance(l, r),
            dev = Math.abs(sep - angle * scale);
          // A fractional tick with an exact power-of-two denominator is representable here.
          const nextDev = Math.abs(distance(l, r + speed / 16) - angle * scale);
          data.push({
            kind,
            l: l / scale,
            r: r / scale,
            speed,
            sep: sep / scale,
            dev: dev / scale,
            app: nextDev < dev,
          });
        }
for (const [label, m] of [
  ['main', main],
  ['rewrite', rewrite],
]) {
  let sep = 0,
    dev = 0,
    phase = 0;
  for (const v of data) {
    const a = m.detectAspect(
      { name: 'a', longitude: v.l, longitudeSpeed: 0 },
      { name: 'b', longitude: v.r, longitudeSpeed: v.speed },
      { aspectTypes: [v.kind] },
    );
    assert.ok(a);
    sep = Math.max(sep, Math.abs(a.separation - v.sep));
    dev = Math.max(dev, Math.abs(a.deviation - v.dev));
    phase += a.isApplying !== v.app;
  }
  console.log(
    label,
    data.length,
    'cases; max separation/deviation error (degrees)',
    sep,
    dev,
    'phase mismatches',
    phase,
  );
  if (label === 'rewrite') assert.deepEqual([sep, dev, phase], [0, 0, 0]);
}

const root = fileURLToPath(new URL('../..', import.meta.url));
execFileSync('dune', ['build', 'ocaml/test/aspects_reader.exe'], { cwd: root });
const rows = execFileSync(join(root, '_build/default/ocaml/test/aspects_reader.exe'), {
  encoding: 'utf8',
  input: data.map((v) => [v.kind, v.l, v.r, v.speed].join(' ')).join('\n') + '\n',
})
  .trim()
  .split('\n');
assert.equal(rows.length, data.length);
rows.forEach((line, i) => {
  const [s, d, p] = line.split(' ');
  const v = data[i];
  assert.deepEqual([+s, +d, p === 'true'], [v.sep, v.dev, v.app]);
});
console.log('native', rows.length, 'cases; zero separation, deviation and phase mismatches');
