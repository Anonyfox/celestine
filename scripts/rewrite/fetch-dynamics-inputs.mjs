// Fetches the irreducible inputs of module 3 (Spec.Dynamics): DE440 gravitational parameters and
// one barycentric ICRF state per body at JD 2451545.0 TDB from JPL Horizons. Writes
// ocaml/gen/inputs/epoch_states.tsv. Re-run only to refresh; record the date and hashes.
import { createHash } from 'node:crypto';
import { writeFileSync } from 'node:fs';
import { resolve } from 'node:path';

const root = resolve(import.meta.dirname, '../..');
const AU = 149597870.7; // km, IAU 2012
const DAY = 86400;
const get = async (url) => {
  for (let i = 0; i < 4; i++) {
    const r = await fetch(url);
    if (r.ok) return r.text();
    await new Promise((s) => setTimeout(s, 1000 * (i + 1)));
  }
  throw new Error(`fetch failed: ${url}`);
};

const gmUrl = 'https://naif.jpl.nasa.gov/pub/naif/generic_kernels/pck/gm_de440.tpc';
const gmText = await get(gmUrl);
const gmOf = (code) => {
  const m = gmText.match(new RegExp(`BODY${code}_GM\\s*=\\s*\\(\\s*([0-9.D+E-]+)`));
  if (!m) throw new Error(`no GM for ${code}`);
  return (Number(m[1].replace('D', 'E')) * DAY * DAY) / AU ** 3; // AU^3/day^2
};

// [name, Horizons command, NAIF code for GM or null (massless)]
const bodies = [
  ['Sun', '10', 10],
  ['Mercury', '199', 1],
  ['Venus', '299', 2],
  ['Earth', '399', 399],
  ['Moon', '301', 301],
  ['Mars-system', '4', 4],
  ['Jupiter-system', '5', 5],
  ['Saturn-system', '6', 6],
  ['Uranus-system', '7', 7],
  ['Neptune-system', '8', 8],
  ['Pluto-system', '9', 9],
  ['Chiron', '2060;', null],
  ...[1, 2, 3, 4, 7, 10, 15, 16, 31, 52, 65, 87, 88, 107, 511, 704].map((n) => [
    `asteroid-${n}`,
    `${n};`,
    2000000 + n,
  ]),
];

const state = async (command) => {
  const q = {
    COMMAND: command,
    CENTER: '500@0',
    EPHEM_TYPE: 'VECTORS',
    TLIST: '2451545.0',
    TIME_TYPE: 'TDB',
    VEC_CORR: 'NONE',
    REF_PLANE: 'FRAME',
    REF_SYSTEM: 'ICRF',
    VEC_TABLE: '2',
    OUT_UNITS: 'AU-D',
    CSV_FORMAT: 'YES',
    OBJ_DATA: 'NO',
    VEC_LABELS: 'NO',
  };
  const url = `https://ssd.jpl.nasa.gov/api/horizons.api?format=json&${new URLSearchParams(
    Object.fromEntries(Object.entries(q).map(([k, v]) => [k, `'${v}'`])),
  )}`;
  const { result } = JSON.parse(await get(url));
  const row = result
    .split('$$SOE')[1]
    .split('$$EOE')[0]
    .trim()
    .split(',')
    .map((s) => s.trim());
  if (Number(row[0]) !== 2451545) throw new Error(`epoch ${row[0]} for ${command}`);
  const eph = (result.match(/Target body name:.*|Ephemeris \/ .*|EPHEMERIS.*/g) ?? []).join(' | ');
  return { values: row.slice(2, 8).map(Number), source: eph.slice(0, 160) };
};

const lines = [];
for (const [name, command, code] of bodies) {
  const { values, source } = await state(command);
  const gm = code === null ? 0 : gmOf(code);
  lines.push([name, gm, ...values].join('\t'));
  console.log(name, source);
  await new Promise((s) => setTimeout(s, 300));
}
const header = [
  `# Source: GM from ${gmUrl} (sha256 ${createHash('sha256').update(gmText).digest('hex')}), converted to AU^3/day^2 with AU = ${AU} km;`,
  `# states: JPL Horizons API, barycentric (500@0) ICRF, geometric, TDB 2451545.0, AU and AU/day. Retrieved ${new Date().toISOString().slice(0, 10)}.`,
  '# name\tGM\tx\ty\tz\tvx\tvy\tvz',
];
writeFileSync(
  resolve(root, 'ocaml/gen/inputs/epoch_states.tsv'),
  `${[...header, ...lines].join('\n')}\n`,
);
