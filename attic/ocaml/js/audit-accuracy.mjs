// Fixed independent TT epochs. Compare both runtime implementations to the reference.
import { readFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { getPosition } from 'celestine/ephemeris';
import assert from 'node:assert/strict';
const fixture = JSON.parse(readFileSync(new URL('../test/accuracy/catalog.json', import.meta.url)));
const root = fileURLToPath(new URL('../..', import.meta.url));
export function catalogErrors() {
  execFileSync('dune', ['build', 'ocaml/test/ephemeris_reader.exe'], { cwd: root });
  return Object.fromEntries(
    Object.entries(fixture.bodies)
      .flatMap(([body, { rows }]) =>
        body === 'Pluto'
          ? [
              [body, body, rows.filter(([t]) => t < 2488069)],
              ['PlutoFuture', body, rows.filter(([t]) => t >= 2488069)],
            ]
          : [[body, body, rows]],
      )
      .map(([label, body, rows]) => {
        const values = execFileSync(root + '/_build/default/ocaml/test/ephemeris_reader.exe', {
          input: rows.map(([t]) => body + ' ' + t + ' true false').join('\n') + '\n',
          encoding: 'utf8',
        })
          .trim()
          .split('\n');
        assert.equal(
          rows.length,
          body === 'Moon' || body === 'Sun' ? 30 : label === 'PlutoFuture' ? 33 : 16,
        );
        const max = [0, 0, 0, 0],
          worst = Array(4).fill(null);
        const difference = (a, b) => Math.abs(((a - b + 540) % 360) - 180);
        for (const [i, [t, l, b, r, s]] of rows.entries()) {
          const p = getPosition(body, t);
          for (const [lon, lat, au, v] of [
            [p.longitude, p.latitude, p.distance, p.longitudeSpeed],
            values[i].split(' ').map(Number),
          ]) {
            const errors = [
              3600 * difference(lon, l),
              3600 * Math.abs(lat - b),
              Math.abs(au - r) * 149597870.7,
              3600 * Math.abs(v - s),
            ];
            for (const [k, e] of errors.entries()) {
              assert.ok(Number.isFinite(e));
              if (e > max[k]) {
                max[k] = e;
                worst[k] = t;
              }
            }
          }
        }
        return [label, { max, worst }];
      }),
  );
}
if (process.argv[1] === fileURLToPath(import.meta.url))
  console.log(JSON.stringify(catalogErrors(), null, 2));
