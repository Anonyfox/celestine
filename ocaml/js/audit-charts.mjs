// uv run --python 3.11 --with pyswisseph==2.10.3.2 -- node ocaml/js/audit-charts.mjs
import { execFileSync } from 'node:child_process';
import assert from 'node:assert/strict';
import { fileURLToPath } from 'node:url';
import { calculateChart } from 'celestine/chart';
const root = fileURLToPath(new URL('../..', import.meta.url));
const rows = JSON.parse(
  execFileSync(process.argv[2] ?? 'python3', ['ocaml/gen/accuracy/chart_grid.py'], {
    cwd: root,
    encoding: 'utf8',
  }),
);
assert.equal(rows.length, 64);
execFileSync('dune', ['build', 'ocaml/bench/natal_bench.exe'], { cwd: root });
const native = execFileSync(root + '/_build/default/ocaml/bench/natal_bench.exe', {
  input: rows.map(([birth, dt]) => 'ref ' + [...birth, dt].join(' ')).join('\n') + '\n',
  encoding: 'utf8',
})
  .trim()
  .split('\n');
const max = [0, 0, 0, 0],
  worst = Array(4),
  keys = ['year', 'month', 'day', 'hour', 'minute', 'second', 'timezone', 'latitude', 'longitude'];
function add(k, e, who) {
  assert.ok(Number.isFinite(e));
  if (e > max[k]) {
    max[k] = e;
    worst[k] = who;
  }
}
const arc = (x, y) => Math.abs(((x - y + 540) % 360) - 180) * 3600;
for (const [i, [xs, deltaT, planets, cusps]] of rows.entries()) {
  const birth = Object.fromEntries(keys.map((k, j) => [k, xs[j]]));
  const chart = calculateChart(birth, { deltaT }),
    n = native[i].split(/\s+/).map(Number);
  for (const [j, [l, b, , s]] of planets.entries()) {
    const p = chart.planets[j],
      who = [birth.year, p.name];
    for (const [x, y, v] of [
      [p.longitude, p.latitude, p.longitudeSpeed],
      n.slice(1 + 3 * j, 4 + 3 * j),
    ]) {
      add(0, arc(x, l), who);
      add(1, 3600 * Math.abs(y - b), who);
      add(2, 3600 * Math.abs(v - s), who);
    }
  }
  cusps.forEach((v, j) => {
    for (const x of [chart.houses.cusps[j].longitude, n[46 + j]])
      add(3, arc(x, v), [birth.year, j + 1]);
  });
}
console.log(
  '64 charts, maxima [longitude, latitude, longitude speed/day, cusp] in arcseconds',
  max,
  'worst',
  worst,
);
for (const [k, bound] of [7.1, 1.75, 1.87, 5.47].entries())
  assert.ok(max[k] <= bound, JSON.stringify({ k, max, worst }));
