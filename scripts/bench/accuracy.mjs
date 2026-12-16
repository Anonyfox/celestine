// Offline accuracy report. Run npm run build first. Every measured call goes through the package
// root (dist/index.js); fixtures are read from ocaml/test/fixtures. No network.
import { mkdir, readdir, readFile, writeFile } from 'node:fs/promises';
import {
  calculateAngles,
  deltaTAt,
  findEclipses,
  findLunarPhases,
  findSeasons,
  findSignIngresses,
  findStations,
  getMeanNode,
  getPosition,
  getTrueNode,
  toTT,
} from '../../dist/index.js';
// Moves the Horizons fixtures into the model's own frame of date (checked there against the
// public getHeliocentricPosition).
import { frameCheck, frameOffset, toOurFrame } from '../../ocaml/js/test/frame.mjs';
import { render } from './accuracy/render.mjs';

// Absolute residual guards: approximately 1.5 times the measured maximum, rounded up to two
// significant digits, and never above main's last guard for the same metric (lunar and combined
// eclipses, stations). Counts and matching are checked separately; these are not physical
// uncertainty bounds. Measured maxima at 0.10.0 (2026-12-16) in the trailing comments; "main"
// marks the two metrics that are worse than main's guard (see the page's Known gaps).
export const THRESHOLDS = {
  eclipses: {
    solar: 5, // 3.28 s
    lunar: 18, // 13.35 s
    combined: 18, // 13.35 s
    solarMagnitude: 0.00058, // 0.000386
    lunarUmbralMagnitude: 0.0006, // 0.000395
    lunarPenumbralMagnitude: 0.00077, // 0.000508
  },
  positions: {
    Sun: { longitude: 0.18, latitude: 0.036 }, // 0.118″, 0.024″
    Moon: { longitude: 4.5, latitude: 1.5 }, // 2.95″, 0.94″
    Mercury: { longitude: 0.29, latitude: 0.11 }, // 0.191″, 0.072″
    Venus: { longitude: 0.43, latitude: 0.15 }, // 0.286″, 0.095″
    Mars: { longitude: 0.74, latitude: 0.11 }, // 0.492″, 0.070″
    Jupiter: { longitude: 1.4, latitude: 0.12 }, // 0.896″, 0.076″
    Saturn: { longitude: 0.67, latitude: 0.27 }, // 0.446″, 0.174″
    Uranus: { longitude: 2.1, latitude: 0.31 }, // 1.389″, 0.202″
    Neptune: { longitude: 2.8, latitude: 0.087 }, // 1.844″, 0.058″
    Pluto: { longitude: 1.8, latitude: 0.51 }, // 1.185″, 0.344″
    Chiron: { longitude: 0.31, latitude: 0.23 }, // 0.209″, 0.157″
  },
  node: {
    true: 73, // 48.25″
    mean: 1.1, // 0.678″ vs ERFA faom03; main: 0.19″
  },
  angles: {
    // 3.6e-8″ and 2.0e-8″ (floating-point level); 1e-6″ keeps the guard above ulp noise.
    ascendant: 1e-6,
    midheaven: 1e-6,
  },
  deltaT: {
    '1657–1799': 6.9, // 4.60 s
    '1800–1899': 0.87, // 0.58 s
    '1900–1954': 0.23, // 0.15 s
    '1955–2026': 0.075, // 0.05 s
  },
  timing: {
    'USNO phases 1900–2025': 70, // 46.4 s
    'USNO phases 2026–2100': 120, // 79.3 s; main: 90 s over all years (ΔT extrapolation)
    'USNO seasons 1900–2025': 58, // 38.1 s
    'USNO seasons 2026–2100': 120, // 75.3 s; main: 64 s over all years (ΔT extrapolation)
    'Horizons stations mean': 95, // 65.0 min (Pluto)
    'Horizons stations true': 99, // 75.1 min (Pluto)
    'Horizons ingresses mean': 4400, // 2883 s (Pluto)
    'Horizons ingresses true': 3500, // 2310 s (Pluto)
  },
};
const root = new URL('../../', import.meta.url);
const fixtures = [];
const missing = [];
async function json(path) {
  const value = JSON.parse(await readFile(new URL(path, root), 'utf8'));
  if (path.startsWith('ocaml/')) fixtures.push(path);
  return value;
}
async function optional(path) {
  try {
    return await json(path);
  } catch (error) {
    if (error.code !== 'ENOENT') throw error;
    missing.push(path);
    return null;
  }
}
const wrap = (x) => ((((x + 180) % 360) + 360) % 360) - 180;
const arcsec = (a, b) => Math.abs(wrap(a - b)) * 3600;
const D2R = Math.PI / 180;
const date = (jd) => new Date((jd - 2440587.5) * 86400000).toISOString().slice(0, 10);
function stats(rows, key = 'error') {
  if (!rows.length) throw Error('Empty accuracy sample');
  const sorted = rows.map((r) => Math.abs(r[key])).sort((a, b) => a - b);
  if (!sorted.every(Number.isFinite)) throw Error('Non-finite residual');
  const n = sorted.length;
  return {
    count: n,
    max: sorted[n - 1],
    median: (sorted[Math.floor((n - 1) / 2)] + sorted[Math.floor(n / 2)]) / 2,
    rows,
  };
}
const failures = [];
function guard(name, measured, threshold) {
  if (!Number.isFinite(threshold) || measured > threshold)
    failures.push(`${name}: ${measured} exceeds ${threshold}`);
}

// ---- Frames: ocaml/js/test/frame.mjs (IAU 1976/1980 of date → Celestine's frame) ----

// ---- Eclipses ----
const a = 2458849.5;
const b = 2462867.5; // 2031-01-01, exclusive, TT.
const canon = await json('ocaml/test/fixtures/events/nasa-eclipses.json');
const refs = canon.events.filter((r) => r.jd >= a && r.jd < b);
const found = findEclipses(a, b);
const used = new Set();
const eclipseRows = refs.map((r) => {
  const candidates = found
    .map((e, i) => ({ e, i }))
    .filter(({ e, i }) => !used.has(i) && e.kind === r.kind && Math.abs(e.jd - r.jd) < 1)
    .sort((x, y) => Math.abs(x.e.jd - r.jd) - Math.abs(y.e.jd - r.jd));
  const match = candidates[0];
  if (!match) throw Error(`Missing eclipse: ${r.date} ${r.kind}`);
  used.add(match.i);
  return {
    date: r.date,
    jd: r.jd,
    kind: r.kind,
    referenceType: r.type,
    type: match.e.type,
    actualJD: match.e.jd,
    error: (match.e.jd - r.jd) * 86400,
    utError: (match.e.jdUT - (r.jd - r.deltaT / 86400)) * 86400,
    gammaError: match.e.gamma - r.gamma,
    magnitudeError:
      match.e.magnitude -
      (r.kind === 'solar'
        ? r.magnitude
        : r.type === 'penumbral'
          ? r.penumbralMagnitude
          : r.umbralMagnitude),
    umbralMagnitudeError: r.kind === 'lunar' ? match.e.umbralMagnitude - r.umbralMagnitude : null,
    penumbralMagnitudeError:
      r.kind === 'lunar' ? match.e.penumbralMagnitude - r.penumbralMagnitude : null,
  };
});
if (used.size !== found.length)
  failures.push(`Unmatched Celestine eclipses: ${found.length - used.size}`);
const eclipses = Object.fromEntries(
  ['solar', 'lunar', 'combined'].map((kind) => {
    const rows = eclipseRows.filter((r) => kind === 'combined' || r.kind === kind);
    const result = {
      ...stats(rows),
      canonCount: rows.length,
      foundCount: found.filter((e) => kind === 'combined' || e.kind === kind).length,
      maxMagnitudeError: Math.max(0, ...rows.map((r) => Math.abs(r.magnitudeError))),
      maxUmbralMagnitudeError: Math.max(
        0,
        ...rows.map((r) => Math.abs(r.umbralMagnitudeError ?? 0)),
      ),
      maxPenumbralMagnitudeError: Math.max(
        0,
        ...rows.map((r) => Math.abs(r.penumbralMagnitudeError ?? 0)),
      ),
      typeAgreement: rows.filter((r) => r.type === r.referenceType).length,
    };
    guard(`eclipses.${kind} seconds`, result.max, THRESHOLDS.eclipses[kind]);
    if (result.typeAgreement !== result.canonCount)
      failures.push(`Eclipse type disagreements: ${kind}`);
    return [kind, result];
  }),
);
guard(
  'eclipses.solar magnitude',
  eclipses.solar.maxMagnitudeError,
  THRESHOLDS.eclipses.solarMagnitude,
);
guard(
  'eclipses.lunar umbral magnitude',
  eclipses.lunar.maxUmbralMagnitudeError,
  THRESHOLDS.eclipses.lunarUmbralMagnitude,
);
guard(
  'eclipses.lunar penumbral magnitude',
  eclipses.lunar.maxPenumbralMagnitudeError,
  THRESHOLDS.eclipses.lunarPenumbralMagnitude,
);
const recentCanon = await json('ocaml/test/fixtures/events/nasa-eclipses-2026-2028.json');
const eclipses2026To2028 = recentCanon.events.map((r) => {
  const row = eclipseRows.find((e) => e.date === r.date && e.kind === r.kind);
  if (!row) throw Error(`Missing 2026–2028 eclipse ${r.date}`);
  return row;
});

// ---- Positions ----
const positions = {};
let maxFrameOffset = 0;
const bodies = [
  'Sun',
  'Moon',
  'Mercury',
  'Venus',
  'Mars',
  'Jupiter',
  'Saturn',
  'Uranus',
  'Neptune',
  'Pluto',
  'Chiron',
];
for (const body of bodies) {
  const fixture = await json(`ocaml/test/fixtures/horizons/${body.toLowerCase()}.json`);
  const rows = fixture.rows.map(([jd, , lon, lat]) => {
    const p = getPosition(body, jd);
    const reference = toOurFrame(jd, lon, lat);
    maxFrameOffset = Math.max(maxFrameOffset, arcsec(reference.longitude, lon));
    return {
      jd,
      date: date(jd),
      error: arcsec(p.longitude, reference.longitude),
      latitudeError: arcsec(p.latitude, reference.latitude),
    };
  });
  const result = {
    ...stats(rows),
    maxLatitude: stats(rows, 'latitudeError').max,
    start: date(Math.min(...rows.map((r) => r.jd))),
    end: date(Math.max(...rows.map((r) => r.jd))),
  };
  positions[body] = result;
  guard(`positions.${body} longitude arcsec`, result.max, THRESHOLDS.positions[body]?.longitude);
  guard(
    `positions.${body} latitude arcsec`,
    result.maxLatitude,
    THRESHOLDS.positions[body]?.latitude,
  );
}

// ---- Lunar node ----
const rawNode = await optional('ocaml/test/fixtures/nodes/moon-node.json');
const nodeFixture = await optional('ocaml/test/fixtures/nodes/erfa-node.json');
const node = {};
if (rawNode && nodeFixture) {
  if (
    rawNode.rows.length !== nodeFixture.rows.length ||
    rawNode.rows.some((r, i) => r.jd !== nodeFixture.rows[i].jd)
  )
    throw Error('Node reference epochs differ');
  for (const kind of ['true', 'mean']) {
    const rows = nodeFixture.rows.map((r) => ({
      jd: r.jd,
      error: arcsec(
        (kind === 'true' ? getTrueNode(r.jd) : getMeanNode(r.jd)).northNode,
        kind === 'true' ? r.osculatingNode : r.meanNode,
      ),
    }));
    node[kind] = stats(rows);
    guard(`node.${kind} arcsec`, node[kind].max, THRESHOLDS.node[kind]);
  }
}

// ---- Ascendant and MC ----
// ERFA gmst82 (IAU 1982 GMST) and obl80 (IAU 1980 mean obliquity), evaluated at UT as the fixture
// generator does, transcribed from ERFA (eraGmst82, eraObl80); the angle geometry is Celestine's.
function gmst82(jd) {
  const t = (jd - 2451545) / 36525;
  const f = 86400 * (jd % 1);
  const s = 24110.54841 - 43200 + (8640184.812866 + (0.093104 - 6.2e-6 * t) * t) * t + f;
  const g = (7.27220521664304e-5 * s) % (2 * Math.PI);
  return (g < 0 ? g + 2 * Math.PI : g) / D2R;
}
const obl80 = (jd) => {
  const t = (jd - 2451545) / 36525;
  return (84381.448 + (-46.815 + (-0.00059 + 0.001813 * t) * t) * t) / 3600;
};
const angleFixture = await optional('ocaml/test/fixtures/houses/erfa-angles.json');
const angles = {};
if (angleFixture) {
  const calculated = angleFixture.rows.map((r) => ({
    r,
    p: calculateAngles(gmst82(r.jd) + r.longitude, obl80(r.jd), r.latitude),
  }));
  for (const kind of ['ascendant', 'midheaven']) {
    angles[kind] = stats(calculated.map(({ r, p }) => ({ ...r, error: arcsec(p[kind], r[kind]) })));
    guard(`angles.${kind} arcsec`, angles[kind].max, THRESHOLDS.angles[kind]);
  }
}

// ---- ΔT ----
const deltaRows = [];
for (const file of (await readdir(new URL('ocaml/test/fixtures/delta-t/', root)))
  .filter((f) => f.endsWith('.json'))
  .sort()) {
  const fixture = await json(`ocaml/test/fixtures/delta-t/${file}`);
  for (const [year, reference] of fixture.rows)
    deltaRows.push({
      year,
      source: file,
      reference,
      error: deltaTAt(2451545 + (year - 2000) * 365.25) - reference,
    });
}
const deltaT = {};
for (const [name, start, end] of [
  ['1657–1799', 1657, 1800],
  ['1800–1899', 1800, 1900],
  ['1900–1954', 1900, 1955],
  ['1955–2026', 1955, 2027],
]) {
  deltaT[name] = stats(deltaRows.filter((r) => r.year >= start && r.year < end));
  guard(`deltaT.${name} seconds`, deltaT[name].max, THRESHOLDS.deltaT[name]);
}

// ---- Event timing ----
const timing = {};
for (const kind of ['phases', 'seasons']) {
  const fixture = await json(`ocaml/test/fixtures/events/usno-${kind}.json`);
  const residuals = [];
  for (const [year, rows] of Object.entries(fixture)) {
    const start = Date.UTC(Number(year), 0, 1) / 86400000 + 2440587.5;
    const end = Date.UTC(Number(year) + 1, 0, 1) / 86400000 + 2440587.5;
    const actual = (kind === 'phases' ? findLunarPhases : findSeasons)(toTT(start), toTT(end));
    if (actual.length !== rows.length)
      throw Error(`USNO ${kind} count ${year}: ${actual.length}/${rows.length}`);
    rows.forEach(([jd], i) => {
      residuals.push({ jd, year: Number(year), error: (actual[i].jdUT - jd) * 86400 });
    });
  }
  // USNO's UT after 2025 rests on its own ΔT extrapolation, Celestine's on its own: reported apart.
  timing[`USNO ${kind} 1900–2025`] = {
    ...stats(residuals.filter((r) => r.year <= 2025)),
    unit: 's',
  };
  timing[`USNO ${kind} 2026–2100`] = {
    ...stats(residuals.filter((r) => r.year > 2025)),
    unit: 's',
  };
}
const stationRefs = await json('ocaml/test/fixtures/events/horizons-stations.json');
for (const frame of ['mean', 'true']) {
  const residuals = stationRefs.map((r) => {
    const jd = frame === 'mean' ? r.jdMean : r.jd;
    const actual = findStations(r.body, jd - 10, jd + 10, { includeNutation: frame === 'true' });
    if (actual.length !== 1 || actual[0].type !== r.type)
      throw Error(`Station mismatch ${r.body} ${jd}`);
    return { jd, body: r.body, error: (actual[0].jd - jd) * 1440 };
  });
  timing[`Horizons stations ${frame}`] = { ...stats(residuals), unit: 'min' };
}
// Ingress references are moved by the same frame conversion as the positions: Horizons' crossing
// of the sign boundary λ in its frame happens where our longitude is λ + offset, i.e. offset/speed
// earlier on our clock.
const eventRefs = await json('ocaml/test/fixtures/events/horizons-events.json');
for (const frame of ['mean', 'true']) {
  const includeNutation = frame === 'true';
  const rows = eventRefs
    .filter((r) => r.kind === 'ingress')
    .map((r) => {
      const jd = frame === 'mean' ? r.jdMean : r.jd;
      const actual = findSignIngresses(r.body, jd - 0.2, jd + 0.2, { includeNutation });
      if (actual.length !== 1) throw Error(`Ingress mismatch ${r.body} ${jd}`);
      const speed = getPosition(r.body, jd, { includeNutation }).longitudeSpeed;
      const reference = jd - frameOffset(jd, r.angle) / speed;
      return { jd, body: r.body, error: (actual[0].jd - reference) * 86400 };
    });
  timing[`Horizons ingresses ${frame}`] = { ...stats(rows), unit: 's' };
}
for (const [name, result] of Object.entries(timing))
  guard(`timing.${name} ${result.unit}`, result.max, THRESHOLDS.timing[name]);
for (const path of missing) failures.push(`Missing required reference fixture: ${path}`);
const report = {
  version: (await json('package.json')).version,
  runDate: new Date().toISOString(),
  nodeVersion: process.version,
  fixtures: [...new Set(fixtures)].sort(),
  missing,
  frame: { maxOffsetArcsec: maxFrameOffset, packageCheckArcsec: frameCheck },
  thresholds: THRESHOLDS,
  eclipses,
  eclipses2026To2028,
  positions,
  node,
  angles,
  deltaT,
  timing,
  failures,
};
await mkdir(new URL('docs/accuracy/', root), { recursive: true });
await writeFile(
  new URL('docs/accuracy/accuracy.json', root),
  `${JSON.stringify(report, null, 2)}\n`,
);
await writeFile(new URL('docs/accuracy/index.html', root), render(report));
console.table([
  ...Object.entries(eclipses).map(([name, s]) => ({
    metric: `Eclipses ${name} (${s.count}/${s.canonCount})`,
    max: s.max.toFixed(4),
    median: s.median.toFixed(4),
    unit: 's',
  })),
  ...Object.entries(eclipses).map(([name, s]) => ({
    metric: `Eclipses ${name} magnitude / umbral / penumbral`,
    max: `${s.maxMagnitudeError.toFixed(6)} / ${s.maxUmbralMagnitudeError.toFixed(6)} / ${s.maxPenumbralMagnitudeError.toFixed(6)}`,
    median: '',
    unit: '',
  })),
  ...Object.entries(positions).flatMap(([name, s]) => [
    {
      metric: `${name} longitude`,
      max: s.max.toFixed(4),
      median: s.median.toFixed(4),
      unit: 'arcsec',
    },
    { metric: `${name} latitude`, max: s.maxLatitude.toFixed(4), median: '', unit: 'arcsec' },
  ]),
  ...[...Object.entries(node), ...Object.entries(angles)].map(([name, s]) => ({
    metric: name,
    max: s.max.toFixed(6),
    median: s.median.toFixed(6),
    unit: 'arcsec',
  })),
  ...[...Object.entries(deltaT), ...Object.entries(timing)].map(([name, s]) => ({
    metric: name,
    max: s.max.toFixed(4),
    median: s.median.toFixed(4),
    unit: s.unit ?? 's',
  })),
]);
if (failures.length) console.error(failures.join('\n'));
if (process.argv.includes('--check') && failures.length) process.exitCode = 1;
