// Run from the repository root after dune build --profile release @ocaml/bench/propagation/melange ocaml/bench/propagation/runner.exe
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { build } from 'esbuild';
import { gzipSync } from 'fflate';
import assert from 'node:assert/strict';
const dir = resolve('.cache/propagation-trial');
fs.mkdirSync(dir, { recursive: true });
const gen = resolve('_build/default/ocaml/bench/propagation/generated/ocaml/bench/propagation');
const runner = resolve('_build/default/ocaml/bench/propagation/runner.exe');
const epoch = 2451545;
const cases = [
  ['cold Chiron', epoch + 36525.125, 1, 1],
  ['dense 30 days', epoch + 0.125, 720, 5, 1 / 24],
  ['cold past', epoch - 36525.125, 1],
  ['cold future', epoch + 36525.125, 1],
  ['scan near epoch', epoch + 0.125, 180],
  ['scan distant', epoch + 36525.125, 180],
];
const names = ['Chiron', 'Ceres', 'Pallas', 'Juno', 'Vesta'];
async function make(model) {
  const contents =
    model === 'fit'
      ? 'import {scan} from "./fitted.js"; export const create=(_step,nutation)=>scan(nutation);'
      : 'export {batch} from "./trial.js"; import {scan} from "./trial.js"; export const create=(step,nutation)=>scan(nutation,step);';
  const {
    outputFiles: [out],
  } = await build({
    stdin: { contents, resolveDir: gen },
    alias: { celestine: resolve(gen, '../../../node_modules/celestine') },
    format: 'esm',
    platform: 'neutral',
    minify: true,
    bundle: true,
    write: false,
  });
  fs.writeFileSync(dir + '/' + model + '.mjs', out.contents);
  return [out.contents.length, gzipSync(out.contents, { level: 9, mtime: 0 }).length];
}
function bench(create, step, t, n, bodies, stride) {
  const start = performance.now();
  const read = create(step, false);
  let sum = 0;
  for (let i = 0; i < n; ++i)
    for (let b = 10; b < 10 + bodies; ++b) {
      const p = read(b, t + i * stride);
      sum += p.longitude + p.latitude + p.distance + p.longitudeSpeed;
    }
  return [performance.now() - start, sum];
}
if (process.argv[2] === 'worker') {
  const [model, step, t, n, bodies, stride] = process.argv.slice(3);
  const { create } = await import(pathToFileURL(dir + '/' + model + '.mjs'));
  console.log(JSON.stringify(bench(create, +step, +t, +n, +bodies, +stride)));
} else {
  for (const model of ['fit', 'orbit']) console.log(model, 'minified/gzip', await make(model));
  const source = JSON.parse(fs.readFileSync('ocaml/test/accuracy/small-body-boundaries.json'));
  const boundary = names.flatMap((name, i) => source[name].map((row) => [10 + i, ...row]));
  const interior = names.flatMap((name, i) =>
    ['obs400', 'obs100-2000-2050', 'obs60-2020-2030'].flatMap((prefix) =>
      JSON.parse(
        fs.readFileSync('scripts/chiron/holdout/' + prefix + '-' + name.toLowerCase() + '.json'),
      ).rows.map((row) => [10 + i, ...row]),
    ),
  );
  assert.equal(boundary.length, 400);
  assert.equal(interior.length, 2800);
  function arc(l, b, lon, lat) {
    const rad = Math.PI / 180;
    const h =
      Math.sin(((b - lat) * rad) / 2) ** 2 +
      Math.cos(b * rad) * Math.cos(lat * rad) * Math.sin(((l - lon) * rad) / 2) ** 2;
    return (7200 * Math.asin(Math.sqrt(h))) / rad;
  }
  const encounters = JSON.parse(
    fs.readFileSync('ocaml/test/accuracy/chiron-encounters.json'),
  ).rows.map((row) => [10, ...row]);
  assert.equal(encounters.length, 21);
  for (const [label, rows, nutation] of [
    ['Saturn encounters', encounters, true],
    ['extensions', boundary, false],
    ['interior', interior, true],
  ]) {
    rows.sort((a, b) => Math.abs(a[1] - epoch) - Math.abs(b[1] - epoch));
    const input = rows.map(([b, jd]) => b + ' ' + jd).join('\n') + '\n';
    for (const model of ['fit', 'orbit']) {
      const { create } = await import(pathToFileURL(dir + '/' + model + '.mjs'));
      const read = create(2, nutation);
      const native = execFileSync(
        runner,
        [model === 'fit' ? 'fit' : '2', ...(nutation ? ['true'] : [])],
        { input, encoding: 'utf8' },
      )
        .trim()
        .split('\n');
      assert.equal(native.length, rows.length);
      const maxima = names.map(() => [0, 0, 0]);
      let parity = 0,
        parityRate = 0;
      rows.forEach(([b, jd, l, lat, au, v], i) => {
        const p = read(b, jd),
          n = native[i].split(' ').map(Number),
          m = maxima[b - 10];
        for (const [ll, bb, rr, vv] of [
          [p.longitude, p.latitude, p.distance, p.longitudeSpeed],
          n,
        ]) {
          m[0] = Math.max(m[0], arc(ll, bb, l, lat));
          if (au !== undefined) {
            m[1] = Math.max(m[1], Math.abs(rr - au) * 149597870.7);
            m[2] = Math.max(m[2], Math.abs(vv - v) * 3600);
          }
        }
        parity = Math.max(parity, arc(p.longitude, p.latitude, n[0], n[1]));
        parityRate = Math.max(parityRate, Math.abs(p.longitudeSpeed - n[3]) * 3600);
      });
      console.log(
        label,
        model,
        label === 'extensions' ? 'max [arcsec,km,arcsec/day]' : 'max angle (arcsec)',
        Object.fromEntries(
          names.flatMap((name, i) =>
            rows.some((row) => row[0] === 10 + i)
              ? [[name, label === 'extensions' ? maxima[i] : maxima[i][0]]]
              : [],
          ),
        ),
        'native-JS direction/rate',
        parity,
        parityRate,
      );
      assert(parity < 0.015 && parityRate < 0.005);
      const limits =
        model === 'fit' ? [0.75, 0.94, 0.79, 0.84, 0.85] : [0.35, 0.4, 0.27, 0.26, 0.54];
      assert(maxima.every((m, i) => m[0] < limits[i]));
      if (label === 'Saturn encounters') assert(maxima[0][0] < (model === 'fit' ? 0.46 : 0.15));
      if (label === 'extensions' && model === 'orbit')
        assert(maxima.every((m) => m[1] < 425 && m[2] < 0.017));
    }
  }
  // Fresh propagation from the epoch must reproduce every bit of a batched result.
  const { batch, create } = await import(pathToFileURL(dir + '/orbit.mjs'));
  const probe = [
    epoch - 3.9999,
    epoch + 36525.125,
    epoch,
    epoch - 36525.125,
    epoch + 2.00001,
    epoch - 3.9999,
  ];
  const queries = probe.flatMap((jd) => names.map((_, i) => [i + 10, jd]));
  const batched = batch(2, queries);
  for (let i = 0; i < queries.length; i++)
    assert.deepEqual(batched[i], create(2, false)(...queries[i]));
  console.log('Exact cold/batch agreement on', queries.length, 'reordered queries');
  const fine = create(1, false),
    coarse = create(2, false);
  let convergence = 0;
  for (const [b, jd] of boundary) {
    const p = fine(b, jd),
      q = coarse(b, jd);
    convergence = Math.max(convergence, arc(p.longitude, p.latitude, q.longitude, q.latitude));
  }
  console.log('Largest 2-day vs 1-day angular difference', convergence, 'arcsec');
  assert(convergence < 0.08);
  if (process.argv.includes('--accuracy-only')) process.exit(0);
  const median = (x) => x.sort((a, b) => a - b)[Math.floor(x.length / 2)];
  for (const [label, t, n, bodies = 5, stride = 1] of cases) {
    for (const model of ['fit', 'orbit']) {
      const js = [],
        native = [];
      for (let round = 0; round < 7; ++round) {
        const [ms, sum] = JSON.parse(
          execFileSync(process.execPath, [
            process.argv[1],
            'worker',
            model,
            '2',
            String(t),
            String(n),
            String(bodies),
            String(stride),
          ]),
        );
        const [wall, ns] = execFileSync(
          runner,
          [
            model === 'fit' ? 'fit' : '2',
            'bench',
            String(t),
            String(n),
            String(bodies),
            String(stride),
          ],
          { encoding: 'utf8' },
        )
          .trim()
          .split(' ')
          .map(Number);
        assert(Math.abs(sum - ns) / n < 1e-5);
        js.push(ms);
        native.push(wall);
      }
      console.log(label, model, 'median ms JS/native', median(js), median(native));
    }
  }
}
