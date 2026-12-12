import assert from 'node:assert/strict';
import { readFile, writeFile } from 'node:fs/promises';

// Q45 includes deflection and aberration in ICRF. Rotate that direction to
// mean ecliptic of date independently of the OCaml observer transformation.
export async function writeMeanDirections({ query, rad, meanEcliptic }) {
  const out = { quantity: 45, center: '500@399', time: 'TT', bodies: {} };
  for (const [body, id] of [['Jupiter', '599'], ['Saturn', '699']]) {
    const url = new URL('../../../src/ephemeris/__fixtures__/horizons/' + body.toLowerCase() + '.json', import.meta.url);
    const dates = JSON.parse(await readFile(url)).rows.map(([t]) => t);
    const { rows, sources } = await query(id, dates, 'OBSERVER', undefined, undefined, '45');
    assert.equal(rows.length, dates.length);
    out.bodies[body] = { id, sources, rows: rows.map(([t, , , ra, dec], i) => {
      assert.equal(+t, dates[i]);
      const l = +ra * rad, b = +dec * rad;
      const [lon, lat] = meanEcliptic(+t, [Math.cos(l)*Math.cos(b), Math.sin(l)*Math.cos(b), Math.sin(b)]);
      assert.ok(Number.isFinite(lon + lat));
      return [+t, lon, lat];
    }) };
  }
  // Legacy DE440 barycentre minima supply only window centres for this audit.
  const seeds = [2444605.144676418, 2444668.254087185, 2444809.6883246154];
  out.passes = {};
  const epochs = seeds.flatMap(t => Array.from({ length: 25 }, (_, i) => t + (i - 12) / 32));
  for (const id of ['599', '699', '5', '6']) {
    const { rows } = await query(id, epochs, 'OBSERVER', undefined, undefined, '2,31');
    assert.equal(rows.length, epochs.length);
    out.passes[id] = rows.map(([t, , , ra, dec, lon, lat], i) => {
      assert.ok(Math.abs(+t - epochs[i]) < 1e-8);
      const coordinates = [ra, dec, lon, lat];
      assert.ok(coordinates.every(s => s.length && Number.isFinite(Number(s))));
      return [+t, ...coordinates.map(Number)];
    });
  }
  await writeFile(new URL('../../test/accuracy/giant-centres.json', import.meta.url), JSON.stringify(out, null, 2) + '\n');
}
