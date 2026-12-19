// Reference data for module 11 phase B (rise, set, culmination, twilight): USNO one-day tables and
// JPL Horizons observer tables at public sites, 1950–2025 (observed ΔT). Writes
// ocaml/test/fixtures/events/usno-rstt.json and horizons-horizon.json. Logs every request.
//
// Horizons: airless apparent topocentric elevation (quantity 4), angular diameter (13) and local
// apparent hour angle (42) at 2-minute TT steps over the day; each event time is the root of the
// cubic through the four samples around the sign change (elevation − h₀, or hour angle − 0/12 h),
// h₀ = −(34′ + diameter/2) for rise and set (upper limb, standard refraction), −6° for civil
// twilight (Sun's centre). Usage: node scripts/fixtures/fetch-horizon-events.mjs
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';

const root = resolve(import.meta.dirname, '../..');
const sites = [
  { name: 'Greenwich', lat: 51.4769, lon: 0.0, h: 46 },
  { name: 'equator 78.5° W', lat: 0.0, lon: -78.5, h: 0 },
  { name: '33.87° S 151.21° E', lat: -33.87, lon: 151.21, h: 0 },
  { name: '64.15° N 21.94° W', lat: 64.15, lon: -21.94, h: 0 },
  { name: '69.65° N 18.96° E', lat: 69.65, lon: 18.96, h: 0 },
];
let seed = 0x2b0b;
const rand = () => {
  seed = (seed * 1103515245 + 12345) >>> 0;
  return seed / 2 ** 32;
};
const days = (n) =>
  Array.from({ length: n }, () => {
    const d = new Date(Date.UTC(1950, 0, 1) + Math.floor(rand() * 27393) * 86400000); // to 2024-12-31
    return d.toISOString().slice(0, 10);
  });
const next = (date) =>
  new Date(Date.parse(`${date}T00:00:00Z`) + 86400000).toISOString().slice(0, 10);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
// FETCH_CACHE=<dir> (development only): keep responses between runs
const cacheDir = process.env.FETCH_CACHE;
if (cacheDir) mkdirSync(cacheDir, { recursive: true });
const get = async (url) => {
  const key = cacheDir && resolve(cacheDir, `${createHash('sha1').update(url).digest('hex')}.json`);
  if (key && existsSync(key)) return JSON.parse(readFileSync(key, 'utf8'));
  const j = await fetchJson(url);
  if (key) writeFileSync(key, JSON.stringify(j));
  return j;
};
const fetchJson = async (url) => {
  for (let k = 0; k < 4; k++) {
    try {
      const r = await fetch(url);
      if (r.ok) return await r.json();
      console.error(`HTTP ${r.status} ${url}`);
    } catch (e) {
      console.error(`retry ${k + 1}: ${e.message}`);
    }
    await sleep(2000 * (k + 1));
  }
  throw new Error(`failed: ${url}`);
};
const jdOf = (date, hm) => {
  const [y, m, d] = date.split('-').map(Number);
  const [hh, mm] = hm.split(':').map(Number);
  return Date.UTC(y, m - 1, d, hh, mm) / 86400000 + 2440587.5;
};

// cubic through (t_i, v_i), i = 0..3: root in [t1, t2] by bisection on the Lagrange form
const cubicRoot = (t, v) => {
  const p = (x) =>
    v.reduce(
      (s, vi, i) =>
        s + vi * t.reduce((q, tj, j) => (j === i ? q : (q * (x - tj)) / (t[i] - tj)), 1),
      0,
    );
  let a = t[1],
    b = t[2],
    fa = p(a);
  for (let k = 0; k < 60; k++) {
    const m = (a + b) / 2,
      fm = p(m);
    if (fm < 0 === fa < 0) {
      a = m;
      fa = fm;
    } else b = m;
  }
  return (a + b) / 2;
};
const crossings = (rows, value, kinds) => {
  const out = [];
  for (let i = 1; i + 2 < rows.length; i++) {
    const a = value(rows[i]),
      b = value(rows[i + 1]);
    // a sign change across a wrap (hour angle ±12 h) is a jump, not a crossing
    if (a === null || b === null || a < 0 === b < 0 || Math.abs(b - a) > 3) continue;
    const idx = [i - 1, i, i + 1, i + 2];
    const vs = idx.map((k) => value(rows[k]));
    if (vs.some((x, k) => x === null || (k > 0 && Math.abs(x - vs[k - 1]) > 3))) continue;
    out.push({
      jd: cubicRoot(
        idx.map((k) => rows[k].jd),
        vs,
      ),
      type: kinds(a, b),
    });
  }
  return out;
};

const usno = [];
const horizons = [];
const bodies = [
  ['Sun', '10'],
  ['Moon', '301'],
  ['Mars', '499'],
  ['Jupiter', '599'],
];
for (const site of sites) {
  for (const date of days(12)) {
    const u = await get(
      `https://aa.usno.navy.mil/api/rstt/oneday?date=${date}&coords=${site.lat},${site.lon}&tz=0`,
    );
    const d = u.properties.data;
    // polar day or night: phenomena without a time are left out
    const pick = (list) =>
      (list ?? [])
        .filter((e) => typeof e.time === 'string')
        .map((e) => ({ phen: e.phen, jdUT: jdOf(date, e.time) }));
    usno.push({ site, date, sun: pick(d.sundata), moon: pick(d.moondata) });
    console.log(
      `usno ${site.name} ${date}: ${d.sundata?.length ?? 0} sun, ${d.moondata?.length ?? 0} moon`,
    );
    await sleep(400);
    for (const [name, id] of bodies) {
      const q = new URLSearchParams({
        format: 'json',
        COMMAND: `'${id}'`,
        OBJ_DATA: "'NO'",
        MAKE_EPHEM: "'YES'",
        EPHEM_TYPE: "'OBSERVER'",
        CENTER: "'coord@399'",
        COORD_TYPE: "'GEODETIC'",
        SITE_COORD: `'${site.lon},${site.lat},${site.h / 1000}'`,
        START_TIME: `'${date} 00:00'`,
        STOP_TIME: `'${next(date)} 00:00'`,
        STEP_SIZE: "'2m'",
        TIME_TYPE: "'TT'",
        QUANTITIES: "'4,13,42'",
        APPARENT: "'AIRLESS'",
        ANG_FORMAT: "'DEG'",
        CSV_FORMAT: "'YES'",
        EXTRA_PREC: "'YES'",
        CAL_FORMAT: "'JD'",
      });
      const r = await get(`https://ssd.jpl.nasa.gov/api/horizons.api?${q}`);
      const body = r.result.split('$$SOE')[1].split('$$EOE')[0].trim().split('\n');
      const rows = body.map((l) => {
        const c = l.split(',').map((s) => s.trim());
        // JD, (solar/lunar presence flags), Azi, Elev, Ang-diam, LHA
        const num = c.filter((s) => s !== '' && !Number.isNaN(Number(s))).map(Number);
        return { jd: num[0], az: num[1], el: num[2], diam: num[3], lha: num[4] };
      });
      const h0 = (row) => -(34 / 60 + row.diam / 7200);
      const ev = [
        ...crossings(
          rows,
          (r) => r.el - h0(r),
          (a) => (a < 0 ? 'rise' : 'set'),
        ),
        ...crossings(
          rows,
          (r) => {
            const x = ((r.lha % 24) + 24) % 24;
            return x > 12 ? x - 24 : x;
          },
          () => 'upper',
        ),
        ...crossings(
          rows,
          (r) => (((r.lha % 24) + 24) % 24) - 12,
          () => 'lower',
        ),
      ];
      if (name === 'Sun')
        ev.push(
          ...crossings(
            rows,
            (r) => r.el + 6,
            (a) => (a < 0 ? 'civil-dawn' : 'civil-dusk'),
          ),
        );
      horizons.push({ site, date, body: name, events: ev.sort((x, y) => x.jd - y.jd) });
      console.log(`horizons ${site.name} ${date} ${name}: ${ev.length} events`);
      await sleep(400);
    }
  }
}
const dir = resolve(root, 'ocaml/test/fixtures/events');
writeFileSync(resolve(dir, 'usno-rstt.json'), `${JSON.stringify(usno)}\n`);
writeFileSync(resolve(dir, 'horizons-horizon.json'), `${JSON.stringify(horizons)}\n`);
console.log(`wrote ${usno.length} USNO days, ${horizons.length} Horizons tables`);
