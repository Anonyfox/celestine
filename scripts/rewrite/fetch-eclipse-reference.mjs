// Reference data for module 11 phase C (eclipses): the NASA Canon's shadow definitions applied to
// JPL Horizons positions. Writes ocaml/test/fixtures/events/horizons-eclipse-geometry.json and
// horizons-eclipse-local.json. Logs every request; FETCH_CACHE=<dir> keeps responses (dev only).
//
// Global: for every eclipse of nasa-eclipses.json (2019–2030), Horizons' geocentric apparent
// RA/Dec (true equator and equinox of date) and distance of the Sun and the Moon at 2-minute TT
// steps over ±4.5 h. Each sample gives the Canon quantities (Earth equatorial radius 6378.137 km,
// k = 0.2725076 / 0.272281, R☉ = 696 000 km, umbra enlarged 1%); greatest eclipse is the minimum
// of ρ² from the cubic through the four samples around it, gamma and magnitudes are evaluated on
// the cubically interpolated vectors there, and the lunar contacts are the cubic roots of the
// magnitudes at 0 and 1.
// Local: for the cities of nasa-solar-local-2026.json, topocentric apparent RA/Dec, distance and
// airless elevation of the Sun and the Moon at 30-second steps over ±3 h of greatest eclipse:
// contacts from the separation minus the radii, maximum from the minimum of the squared separation
// (smooth where the separation itself has a corner), obscuration there.
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';

const root = resolve(import.meta.dirname, '../..');
const fixtures = resolve(root, 'ocaml/test/fixtures/events');
const cacheDir = process.env.FETCH_CACHE;
if (cacheDir) mkdirSync(cacheDir, { recursive: true });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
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
const get = async (url) => {
  const key = cacheDir && resolve(cacheDir, `${createHash('sha1').update(url).digest('hex')}.json`);
  if (key && existsSync(key)) return JSON.parse(readFileSync(key, 'utf8'));
  const j = await fetchJson(url);
  if (key) writeFileSync(key, JSON.stringify(j));
  await sleep(400);
  return j;
};

const ER = 6378.137,
  AU = 149597870.7;
const KP = 0.2725076,
  KU = 0.272281,
  RS = 696000 / ER;
const rad = Math.PI / 180;
const table = async (id, center, site, t0, t1, step, quantities) => {
  const q = new URLSearchParams({
    format: 'json',
    COMMAND: `'${id}'`,
    OBJ_DATA: "'NO'",
    MAKE_EPHEM: "'YES'",
    EPHEM_TYPE: "'OBSERVER'",
    CENTER: `'${center}'`,
    START_TIME: `'JD${t0.toFixed(6)}'`,
    STOP_TIME: `'JD${t1.toFixed(6)}'`,
    STEP_SIZE: `'${step}'`,
    TIME_TYPE: "'TT'",
    QUANTITIES: `'${quantities}'`,
    ANG_FORMAT: "'DEG'",
    CSV_FORMAT: "'YES'",
    EXTRA_PREC: "'YES'",
    CAL_FORMAT: "'JD'",
    APPARENT: "'AIRLESS'",
    ...(site
      ? { COORD_TYPE: "'GEODETIC'", SITE_COORD: `'${site.longitude},${site.latitude},0'` }
      : {}),
  });
  const r = await get(`https://ssd.jpl.nasa.gov/api/horizons.api?${q}`);
  if (!r.result.includes('$$SOE')) throw new Error(r.result.slice(-400));
  return r.result
    .split('$$SOE')[1]
    .split('$$EOE')[0]
    .trim()
    .split('\n')
    .map((l) =>
      l
        .split(',')
        .map((s) => s.trim())
        .filter((s) => s !== '' && !Number.isNaN(Number(s)))
        .map(Number),
    );
};
// RA, Dec (deg), distance (au) → vector in Earth radii
const vec = (ra, dec, d) => {
  const r = (d * AU) / ER,
    a = ra * rad,
    b = dec * rad;
  return [r * Math.cos(b) * Math.cos(a), r * Math.cos(b) * Math.sin(a), r * Math.sin(b)];
};
const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const norm = (a) => Math.sqrt(dot(a, a));
const sub = (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
const lagrange = (ts, vs, x) =>
  vs.reduce(
    (s, v, i) => s + v * ts.reduce((q, tj, j) => (j === i ? q : (q * (x - tj)) / (ts[i] - tj)), 1),
    0,
  );
const cubicAt = (ts, rows, i, x) => {
  const idx = [i - 1, i, i + 1, i + 2].map((k) => Math.max(0, Math.min(rows.length - 1, k)));
  return (f) =>
    lagrange(
      idx.map((k) => ts[k]),
      idx.map((k) => f(rows[k])),
      x,
    );
};
const bisect = (f, a, b) => {
  let fa = f(a);
  for (let k = 0; k < 60; k++) {
    const m = (a + b) / 2,
      fm = f(m);
    if (fm < 0 === fa < 0) {
      a = m;
      fa = fm;
    } else b = m;
  }
  return (a + b) / 2;
};
// sign changes of g over sampled ts, refined on the cubic through four samples
const crossingsOf = (ts, gs) => {
  const out = [];
  for (let i = 1; i + 2 < ts.length; i++) {
    if (gs[i] < 0 === gs[i + 1] < 0) continue;
    const idx = [i - 1, i, i + 1, i + 2];
    out.push(
      bisect(
        (x) =>
          lagrange(
            idx.map((k) => ts[k]),
            idx.map((k) => gs[k]),
            x,
          ),
        ts[i],
        ts[i + 1],
      ),
    );
  }
  return out;
};
const minimumOf = (ts, ys) => {
  let i = 0;
  for (let k = 1; k < ys.length; k++) if (ys[k] < ys[i]) i = k;
  i = Math.max(1, Math.min(ts.length - 3, i));
  const idx = [i - 1, i, i + 1, i + 2];
  const p = (x) =>
    lagrange(
      idx.map((k) => ts[k]),
      idx.map((k) => ys[k]),
      x,
    );
  // golden section on the cubic over the central bracket
  let a = ts[i - 1],
    b = ts[i + 1];
  const g = (Math.sqrt(5) - 1) / 2;
  for (let k = 0; k < 80; k++) {
    const c = b - g * (b - a),
      d = a + g * (b - a);
    if (p(c) < p(d)) b = d;
    else a = c;
  }
  return (a + b) / 2;
};
const canon = (s, m, solar) => {
  const delta = solar ? sub(s, m) : s;
  const u = delta.map((x) => x / norm(delta));
  const z = dot(m, u);
  const p = sub(
    m,
    u.map((x) => x * z),
  );
  const rho = norm(p);
  if (solar) {
    const D = norm(delta);
    const f1 = (RS + KP) / Math.sqrt(D * D - (RS + KP) ** 2),
      f2 = (RS - KU) / Math.sqrt(D * D - (RS - KU) ** 2);
    return {
      rho2: rho * rho,
      gamma: Math.sign(p[2]) * rho,
      z,
      f1,
      f2,
      l1: z * f1 + KP * Math.sqrt(1 + f1 * f1),
      l2: z * f2 - KU * Math.sqrt(1 + f2 * f2),
    };
  }
  const r = norm(m),
    S = norm(s);
  const pm = Math.asin(1 / r),
    ss = Math.asin(RS / S),
    ps = Math.asin(1 / S),
    sm = Math.asin(KP / r),
    sep = Math.asin(rho / r);
  return {
    rho2: rho * rho,
    gamma: Math.sign(p[2]) * rho,
    umbral: (1.01 * pm - ss + ps + sm - sep) / (2 * sm),
    penumbral: (1.01 * pm + ss + ps + sm - sep) / (2 * sm),
  };
};

const nasa = JSON.parse(readFileSync(resolve(fixtures, 'nasa-eclipses.json'), 'utf8')).events;
const geometry = [];
for (const e of nasa) {
  const t0 = e.jd - 4.5 / 24,
    t1 = e.jd + 4.5 / 24;
  const [sun, moon] = [
    await table('10', '500@399', null, t0, t1, '2m', '2,20'),
    await table('301', '500@399', null, t0, t1, '2m', '2,20'),
  ];
  const ts = sun.map((r) => r[0]);
  const rows = ts.map((_, k) => ({
    s: vec(sun[k][1], sun[k][2], sun[k][3]),
    m: vec(moon[k][1], moon[k][2], moon[k][3]),
  }));
  const solar = e.kind === 'solar';
  const tg = minimumOf(
    ts,
    rows.map((r) => canon(r.s, r.m, solar).rho2),
  );
  const i = ts.findIndex((t) => t > tg) - 1;
  const at = cubicAt(ts, rows, i, tg);
  const s = [0, 1, 2].map((k) => at((r) => r.s[k])),
    m = [0, 1, 2].map((k) => at((r) => r.m[k]));
  const c = canon(s, m, solar);
  const out = { kind: e.kind, nasaJD: e.jd, jd: tg, gamma: c.gamma };
  if (!solar) {
    out.umbralMagnitude = c.umbral;
    out.penumbralMagnitude = c.penumbral;
    const mags = rows.map((r) => canon(r.s, r.m, false));
    const pen = crossingsOf(
        ts,
        mags.map((x) => x.penumbral),
      ),
      umb = crossingsOf(
        ts,
        mags.map((x) => x.umbral),
      ),
      tot = crossingsOf(
        ts,
        mags.map((x) => x.umbral - 1),
      );
    out.contacts = {
      P1: pen[0] ?? null,
      P4: pen[1] ?? null,
      U1: umb[0] ?? null,
      U4: umb[1] ?? null,
      U2: tot[0] ?? null,
      U3: tot[1] ?? null,
    };
  }
  geometry.push(out);
  console.log(
    `geometry ${e.date} ${e.kind}: greatest ${((tg - e.jd) * 86400).toFixed(1)} s from NASA`,
  );
}
writeFileSync(resolve(fixtures, 'horizons-eclipse-geometry.json'), `${JSON.stringify(geometry)}\n`);

const local = JSON.parse(readFileSync(resolve(fixtures, 'nasa-solar-local-2026.json'), 'utf8'));
const greatest = 2461265.241041667;
const cities = [];
for (const c of local.cities) {
  const t0 = greatest - 3 / 24,
    t1 = greatest + 3 / 24;
  const [sun, moon] = [
    await table('10', 'coord@399', c.observer, t0, t1, '720', '2,4,20'),
    await table('301', 'coord@399', c.observer, t0, t1, '720', '2,4,20'),
  ];
  const ts = sun.map((r) => r[0]);
  // columns: JD, RA, Dec, Az, El, delta, deldot
  const sep = [],
    partial = [],
    central = [],
    alt = [];
  for (let k = 0; k < ts.length; k++) {
    const a = vec(sun[k][1], sun[k][2], 1),
      b = vec(moon[k][1], moon[k][2], 1);
    const cr = [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
    const d = Math.atan2(norm(cr), dot(a, b));
    const s = Math.asin(RS / ((sun[k][5] * AU) / ER)),
      rp = Math.asin(KP / ((moon[k][5] * AU) / ER)),
      ru = Math.asin(KU / ((moon[k][5] * AU) / ER));
    sep.push({ d, s, rp });
    partial.push(d - s - rp);
    central.push(d - Math.abs(s - ru));
    alt.push(sun[k][4]);
  }
  // d is V-shaped at a near-central minimum; d² is smooth there
  const tmax = minimumOf(
    ts,
    sep.map((x) => x.d * x.d),
  );
  const p = crossingsOf(ts, partial),
    q = crossingsOf(ts, central);
  const i = ts.findIndex((t) => t > tmax) - 1;
  const at = cubicAt(ts, sep, i, tmax);
  const d = Math.sqrt(
      Math.max(
        0,
        at((x) => x.d * x.d),
      ),
    ),
    s = at((x) => x.s),
    m = at((x) => x.rp);
  const lens = (() => {
    if (d >= s + m) return 0;
    if (d <= Math.abs(s - m)) return Math.min(1, (m / s) ** 2);
    const x = (d * d + s * s - m * m) / (2 * d * s),
      y = (d * d + m * m - s * s) / (2 * d * m);
    return (
      (s * s * Math.acos(x) +
        m * m * Math.acos(y) -
        0.5 * Math.sqrt((-d + s + m) * (d + s - m) * (d - s + m) * (d + s + m))) /
      (Math.PI * s * s)
    );
  })();
  cities.push({
    name: c.name,
    observer: c.observer,
    maximum: tmax,
    magnitude: (s + m - d) / (2 * s),
    obscuration: lens,
    partialBegin: p[0] ?? null,
    partialEnd: p[1] ?? null,
    centralBegin: q[0] ?? null,
    centralEnd: q[1] ?? null,
    sunAltitudeAtEnd: p[1]
      ? cubicAt(ts, alt, ts.findIndex((t) => t > p[1]) - 1, p[1])((x) => x)
      : null,
  });
  console.log(`local ${c.name}: partial ${p.length}, central ${q.length}`);
}
writeFileSync(resolve(fixtures, 'horizons-eclipse-local.json'), `${JSON.stringify(cities)}\n`);
console.log(`wrote ${geometry.length} eclipses, ${cities.length} cities`);
