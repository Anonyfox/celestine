// Reference data for module 12 (charts): JPL Horizons at seeded birth moments (UT) and public
// places. Writes ocaml/test/fixtures/chart/horizons-charts.json. Logs every request.
//
// Per chart: the geocentric apparent ecliptic longitude and latitude of Sun … Pluto (quantity 31,
// true ecliptic and equinox of date) and the local apparent sidereal time at the place (quantity
// 7). Times are UT (Horizons applies its own ΔT), so the exam covers the chart's whole chain:
// civil time → UT → TT → positions, and UT → apparent sidereal time at the place.
// Usage: node scripts/fixtures/fetch-chart-reference.mjs
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';

const root = resolve(import.meta.dirname, '../..');
let seed = 0x12c4a7;
const rand = () => {
  seed = (seed * 1103515245 + 12345) >>> 0;
  return seed / 2 ** 32;
};
// 1900–2024: ΔT observed (both models agree to well under a second); 1800–1899 (Horizons serves every planet's centre from 1800): ΔT from
// telescopic timings, where the two models differ by up to seconds
const charts = Array.from({ length: 40 }, (_, k) => {
  const modern = k < 30;
  const start = modern ? 2415020.5 : 2378496.5;
  const span = modern ? 45656 : 36524;
  return {
    jdUT: Math.round((start + rand() * span) * 86400) / 86400,
    latitude: Math.round((rand() * 130 - 65) * 1e4) / 1e4,
    longitude: Math.round((rand() * 360 - 180) * 1e4) / 1e4,
  };
});
const bodies = {
  Sun: '10',
  Moon: '301',
  Mercury: '199',
  Venus: '299',
  Mars: '499',
  Jupiter: '599',
  Saturn: '699',
  Uranus: '799',
  Neptune: '899',
  Pluto: '999',
};

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const cacheDir = process.env.FETCH_CACHE;
if (cacheDir) mkdirSync(cacheDir, { recursive: true });
const get = async (params) => {
  const url = `https://ssd.jpl.nasa.gov/api/horizons.api?${new URLSearchParams({ format: 'json', MAKE_EPHEM: 'YES', EPHEM_TYPE: 'OBSERVER', CSV_FORMAT: 'YES', TIME_TYPE: 'UT', TLIST_TYPE: 'JD', ANG_FORMAT: 'DEG', EXTRA_PREC: 'YES', OBJ_DATA: 'NO', ...params })}`;
  const key = cacheDir && resolve(cacheDir, `${createHash('sha1').update(url).digest('hex')}.json`);
  if (key && existsSync(key)) return JSON.parse(readFileSync(key, 'utf8'));
  for (let k = 0; k < 4; k++) {
    try {
      console.error(`GET ${params.COMMAND} ${params.CENTER} ${params.QUANTITIES}`);
      const r = await fetch(url);
      if (r.ok) {
        const j = await r.json();
        if (key) writeFileSync(key, JSON.stringify(j));
        await sleep(400);
        return j;
      }
      console.error(`HTTP ${r.status}`);
    } catch (e) {
      console.error(`retry ${k + 1}: ${e.message}`);
    }
    await sleep(2000 * (k + 1));
  }
  throw new Error('failed');
};
// CSV rows between $$SOE and $$EOE, split into trimmed cells
const rows = (j) => {
  const s = j.result;
  const a = s.indexOf('$$SOE'),
    b = s.indexOf('$$EOE');
  if (a < 0 || b < 0) throw new Error(s.slice(0, 2000));
  return s
    .slice(a + 5, b)
    .trim()
    .split('\n')
    .map((l) => l.split(',').map((x) => x.trim()));
};
const header = (j) => {
  const s = j.result;
  const a = s.indexOf('$$SOE');
  const lines = s.slice(0, a).trim().split('\n');
  return lines[lines.length - 2].split(',').map((x) => x.trim());
};

const out = charts.map((c) => ({ ...c, bodies: {} }));
const tlist = charts.map((c) => c.jdUT.toFixed(8)).join(' ');
for (const [name, id] of Object.entries(bodies)) {
  const j = await get({ COMMAND: id, CENTER: '500@399', QUANTITIES: '31', TLIST: tlist });
  const h = header(j);
  const il = h.indexOf('ObsEcLon'),
    ib = h.indexOf('ObsEcLat');
  const rs = rows(j);
  if (rs.length !== charts.length) throw new Error(`${name}: ${rs.length} rows`);
  // Horizons lists the rows in time order, not in the order of TLIST
  const order = charts.map((_, k) => k).sort((a, b) => charts[a].jdUT - charts[b].jdUT);
  rs.forEach((r, k) => {
    out[order[k]].bodies[name] = [Number(r[il]), Number(r[ib])];
  });
}
for (const c of out) {
  const j = await get({
    COMMAND: '10',
    CENTER: 'coord@399',
    COORD_TYPE: 'GEODETIC',
    SITE_COORD: `${c.longitude},${c.latitude},0`,
    QUANTITIES: '7',
    TLIST: c.jdUT.toFixed(8),
  });
  const h = header(j);
  const r = rows(j)[0];
  const v = r[h.indexOf('L_Ap_Sid_Time')];
  // HH MM SS.ssss or decimal hours
  const parts = v.split(/\s+/).map(Number);
  const hours = parts.length === 3 ? parts[0] + parts[1] / 60 + parts[2] / 3600 : parts[0];
  c.siderealTime = hours * 15;
}
const dir = resolve(root, 'ocaml/test/fixtures/chart');
mkdirSync(dir, { recursive: true });
writeFileSync(
  resolve(dir, 'horizons-charts.json'),
  `${JSON.stringify(
    {
      source:
        'JPL Horizons API, observer tables (quantities 31 and 7), retrieved ' +
        new Date().toISOString().slice(0, 10),
      charts: out,
    },
    null,
    1,
  )}\n`,
);
console.error(`wrote ${out.length} charts`);
