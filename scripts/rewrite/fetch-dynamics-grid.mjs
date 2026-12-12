// Exam data for module 3: JPL Horizons barycentric ICRF geometric positions (AU) every 137 days
// (irregular relative to orbital periods), TDB, over 1000–3000 CE or the body's available span.
// Writes ocaml/test/fixtures/dynamics/<name>.tsv. Test data only; never read by engine/generators.
import { mkdirSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';

const root = resolve(import.meta.dirname, '../..');
const out = resolve(root, 'ocaml/test/fixtures/dynamics');
mkdirSync(out, { recursive: true });
const bodies = [
  ['Sun', '10'],
  ['Mercury', '199'],
  ['Venus', '299'],
  ['Earth', '399'],
  ['Moon', '301'],
  ['Mars-system', '4'],
  ['Jupiter-system', '5'],
  ['Saturn-system', '6'],
  ['Uranus-system', '7'],
  ['Neptune-system', '8'],
  ['Pluto-system', '9'],
  ['Chiron', '2060;'],
  ['Ceres', '1;'],
  ['Pallas', '2;'],
  ['Juno', '3;'],
  ['Vesta', '4;'],
];
// Horizons small-body solutions start 1599-12-11; use their span from 1600 on the same 137-day phase.
const small = new Set(['Chiron', 'Ceres', 'Pallas', 'Juno', 'Vesta']);
const phase = (jd) => 2086302.5 + Math.ceil((jd - 2086302.5) / 137) * 137;
const only = process.env.BODIES?.split(',');
const query = (command, start, stop) => {
  const q = {
    COMMAND: command,
    CENTER: '500@0',
    EPHEM_TYPE: 'VECTORS',
    START_TIME: start,
    STOP_TIME: stop,
    STEP_SIZE: '137 d',
    TIME_TYPE: 'TDB',
    VEC_CORR: 'NONE',
    REF_PLANE: 'FRAME',
    REF_SYSTEM: 'ICRF',
    VEC_TABLE: '1',
    OUT_UNITS: 'AU-D',
    CSV_FORMAT: 'YES',
    OBJ_DATA: 'NO',
    VEC_LABELS: 'NO',
  };
  return `https://ssd.jpl.nasa.gov/api/horizons.api?format=json&${new URLSearchParams(
    Object.fromEntries(Object.entries(q).map(([k, v]) => [k, `'${v}'`])),
  )}`;
};
for (const [name, command] of bodies) {
  if (only && !only.includes(name)) continue;
  let result;
  for (let i = 0; i < 4 && !result; i++) {
    const start = small.has(name) ? phase(2305447.5) : 2086302.5;
    const stop = small.has(name) ? Number(process.env.SMALL_STOP ?? 2634166.5) : 2817152.5;
    const r = await fetch(query(command, `JD${start}`, `JD${stop}`));
    if (r.ok) result = (await r.json()).result;
    else await new Promise((s) => setTimeout(s, 2000 * (i + 1)));
  }
  if (!result?.includes('$$SOE')) {
    console.log(name, 'FAILED', result?.slice(-400));
    continue;
  }
  const source = (result.match(/\{source: [^}]+\}/) ?? [''])[0];
  const rows = result
    .split('$$SOE')[1]
    .split('$$EOE')[0]
    .trim()
    .split('\n')
    .map((l) => {
      const c = l.split(',').map((s) => s.trim());
      return [
        Number(c[0]),
        ...[c[2], c[3], c[4]].map((x) => Number(Number(x).toPrecision(13))),
      ].join('\t');
    });
  writeFileSync(
    resolve(out, `${name}.tsv`),
    `# JPL Horizons ${source}, ${command}, barycentric ICRF geometric, TDB, AU; retrieved ${new Date().toISOString().slice(0, 10)}\n# JD_TDB\tx\ty\tz\n${rows.join('\n')}\n`,
  );
  console.log(name, rows.length, source, rows[0].split('\t')[0], rows.at(-1).split('\t')[0]);
  await new Promise((s) => setTimeout(s, 500));
}
