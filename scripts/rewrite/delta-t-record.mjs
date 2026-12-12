// Converts the committed USNO ΔT records (src/time/__fixtures__/delta-t, sha256 inside each file)
// into the generator input ocaml/gen/inputs/usno_delta_t.tsv: "JD×8 <tab> ΔT×10⁴" integers.
// Historic rows (1657–) up to the first monthly row, then all monthly rows. Exact, no rounding
// beyond recovering the integer encodings of the published values.
import { readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';

const root = resolve(import.meta.dirname, '../..');
const read = (n) =>
  JSON.parse(readFileSync(resolve(root, 'src/time/__fixtures__/delta-t', n), 'utf8'));
const historic = read('historic_deltat.data.json');
const monthly = read('deltat.data.json');
const rows = historic.rows.filter(([y]) => y < monthly.rows[0][0]).concat(monthly.rows);
const lines = [
  `# Source: ${historic.source} (sha256 ${historic.sha256}) and ${monthly.source} (sha256 ${monthly.sha256}), retrieved ${monthly.retrieved}`,
  '# JD×8 (UT)\tΔT×10⁴ (s); JD = 2451545 + (year − 2000)·365.25',
];
for (const [y, dt] of rows) {
  const jd8 = (2451545 + (y - 2000) * 365.25) * 8;
  const j = Math.round(jd8);
  if (Math.abs(jd8 - j) > 1e-3) throw new Error(`not on the 1/8-day grid: ${y}`);
  const v = Math.round(dt * 1e4);
  if (Math.abs(dt * 1e4 - v) > 1e-6) throw new Error(`not on the 1e-4 s grid: ${dt}`);
  lines.push(`${j}\t${v}`);
}
writeFileSync(resolve(root, 'ocaml/gen/inputs/usno_delta_t.tsv'), `${lines.join('\n')}\n`);
console.log(`${rows.length} rows`);
