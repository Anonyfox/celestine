import { readFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';
import { join } from 'node:path';
import { housesFromSidereal } from 'celestine/houses';
import { withMainBuild } from './main-build.mjs';
const main = await withMainBuild((dir) => import(pathToFileURL(join(dir, 'dist/houses/index.js'))));
const { rows, obliquity } = JSON.parse(
  readFileSync(new URL('../test/houses/cusps.json', import.meta.url)),
);
const worst = [
  [0, 0],
  [0, 0],
];
for (const [armc, lat, s, ref] of rows) {
  const { ascendant: a, midheaven: m } = main.calculateAngles(armc, obliquity, lat);
  const calc = main[(s === 'whole-sign' ? 'wholeSign' : s) + 'Houses'];
  const old =
    s === 'equal' || s === 'whole-sign'
      ? calc(a)
      : s === 'porphyry'
        ? calc(a, m)
        : calc(a, m, lat, obliquity);
  const next = housesFromSidereal(armc, lat, obliquity, s);
  const zone = Number(Math.abs(lat) >= 90 - obliquity);
  for (const [k, c] of [old.cusps, next.cusps].entries())
    for (const [i, v] of c.entries())
      worst[zone][k] = Math.max(worst[zone][k], Math.abs(((v - ref[i] + 540) % 360) - 180) * 3600);
}
console.log('Maximum cusp errors in arcseconds, main/rewrite, below/inside polar circles', worst);
