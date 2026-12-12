import { planet_positions } from 'celestine/chart.js';
import { DEFAULT_BODIES, checkBody } from './catalog.mjs';
export function planetPositions(ut, bodies = DEFAULT_BODIES.slice(0, 10), options) {
  for (const body of bodies) checkBody(body);
  return planet_positions(options?.includeSpeed, options?.includeNutation, bodies, ut);
}
export { lots as calculateLots } from 'celestine/natal_kernel.js';
import { snapshot } from 'celestine/chart.js';
import { systemTag, publicDivision, publicTag } from './house-system.mjs';
export function chartSnapshot(ut, { latitude, longitude }, system = 'placidus') {
  const chart = snapshot(systemTag(system), latitude, longitude, ut);
  return { ...chart, houses: publicDivision(chart.houses) };
}
import { aspects } from 'celestine/chart.js';
import { compileConfig, publicAspects } from './aspect-bindings.mjs';
export function chartAspects(snapshot, config) {
  return publicAspects(aspects(compileConfig(config), snapshot));
}

import { iter_groups } from 'celestine/aspect_analysis.js';
import { assemble, invalid_field, available_systems, defaults } from 'celestine/natal_kernel.js';
import { resolveInstant, toJulianDate } from './time.mjs';
import { defaultMajorTypes } from './aspect-bindings.mjs';

function mode(value) {
  if (value === false) return 'off';
  if (value === 'true') return 'true_';
  if (value === 'mean' || value === 'both') return value;
  throw new RangeError('Expected mean, true, both or false');
}
const systemNames = {
  'whole-sign': 'Whole Sign',
  equal: 'Equal',
  placidus: 'Placidus',
  koch: 'Koch',
  porphyry: 'Porphyry',
  regiomontanus: 'Regiomontanus',
  campanus: 'Campanus',
};
const neutral = /* @__PURE__ */ Object.freeze({
  state: 'Peregrine',
  strength: 0,
  description: 'No traditional dignity',
});
const chartDefaults = /* @__PURE__ */ Object.freeze({
  houseSystem: 'placidus',
  includeChiron: true,
  includeAsteroids: true,
  includeLots: true,
  includePatterns: true,
  includeNodes: 'true',
  includeLilith: 'mean',
  aspectTypes: defaultMajorTypes,
  aspectOrbs: /* @__PURE__ */ Object.freeze({}),
  minimumAspectStrength: 0,
});
function natalInput(b) {
  return { calendar: b, timezone: b.timezone, latitude: b.latitude, longitude: b.longitude };
}
function birthError(b) {
  if (!b || typeof b !== 'object') return 'birth';
  for (const k of ['year', 'month', 'day']) if (!Number.isInteger(b[k])) return k;
  for (const k of ['hour', 'minute', 'timezone', 'latitude', 'longitude', 'second'])
    if (!Number.isFinite(b[k])) return k;
  return invalid_field(natalInput(b));
}
export function validateBirth(b) {
  const input = b && { ...b, second: b.second === undefined ? 0 : b.second },
    field = birthError(input);
  return field
    ? {
        valid: false,
        errors: [{ field, message: 'Invalid natal ' + field, value: b?.[field] }],
        warnings: [],
      }
    : { valid: true, errors: [], warnings: [], normalized: input };
}
export function getAvailableHouseSystems(latitude, tt) {
  return available_systems(tt, latitude).map(publicTag);
}
export { chartDefaults as DEFAULT_OPTIONS };
// The chart API uses records. Let Aspects visit each membership once, directly
// into the published indexes; no intermediate Map or copies of aspect edges.
function chartIndex(edges) {
  const byBody = Object.create(null),
    byType = Object.create(null);
  const collect = (groups) => (key, edge) => (groups[key] ??= []).push(edge);
  iter_groups(collect(byBody), collect(byType), edges);
  return { byBody, byType };
}
function planet(p) {
  return Object.assign(p.place.zodiac, p.position, {
    name: p.name,
    body: p.body,
    house: p.place.house,
    dignity: p.dignity ?? neutral,
  });
}
function point(p) {
  return Object.assign(p.place.zodiac, {
    name: p.name,
    type: p.model,
    house: p.place.house,
    longitudeSpeed: p.speed,
  });
}
function angle(p, name, abbrev) {
  return Object.assign(p, { name, abbrev });
}
export function calculateChart(birth, options) {
  const validation = validateBirth(birth);
  if (!validation.valid) throw new RangeError(validation.errors[0].message);
  const input = validation.normalized,
    b = natalInput(input),
    ut = toJulianDate(input);
  const o = options ? { ...chartDefaults, ...options } : chartDefaults;
  for (const key of ['includeLots', 'includePatterns', 'includeChiron', 'includeAsteroids'])
    if (typeof o[key] !== 'boolean') throw new TypeError('Expected boolean ' + key);
  const cfg =
    options?.aspectTypes?.length || options?.aspectOrbs || o.minimumAspectStrength
      ? compileConfig({
          aspectTypes: o.aspectTypes?.length ? o.aspectTypes : undefined,
          orbs: o.aspectOrbs,
          minimumStrength: o.minimumAspectStrength,
        })
      : defaults.aspects;
  if (
    !Number.isInteger(o.minimumAspectStrength) ||
    o.minimumAspectStrength < 0 ||
    o.minimumAspectStrength > 100
  )
    throw new RangeError('Expected strength from 0 to 100');
  const resolved = {
    system: systemTag(o.houseSystem),
    chiron: o.includeChiron,
    asteroids: o.includeAsteroids,
    lots: o.includeLots,
    patterns: o.includePatterns,
    nodes: mode(o.includeNodes),
    lilith: mode(o.includeLilith),
    aspects: cfg,
  };
  const instant = resolveInstant(ut, o.deltaT),
    r = assemble(chartIndex, b, resolved, instant);
  const all = publicAspects(r.aspects),
    { byBody, byType } = r.index;
  const count = (kind) => byType[kind]?.length ?? 0;
  const conjunctions = count('conjunction'),
    sextiles = count('sextile'),
    squares = count('square'),
    trines = count('trine'),
    oppositions = count('opposition');
  const system = publicTag(r.division.system);
  return {
    input,
    options: o,
    calculated: {
      ...instant,
      julianDate: ut,
      julianCenturies: r.centuries,
      localSiderealTime: r.lst,
      greenwichSiderealTime: r.gmst,
      obliquity: r.obliquity,
      utcDateTime: r.utc,
      isDaytime: r.day,
    },
    planets: r.planets.map(planet),
    nodes: r.nodes.map(point),
    lilith: r.lilith.map(point),
    lots: r.lots.map((p) =>
      Object.assign(p.place.zodiac, { name: p.name, formula: p.formula, house: p.place.house }),
    ),
    houses: {
      system,
      requested: o.houseSystem,
      systemName: systemNames[system],
      cusps: r.cusps.map((c) => Object.assign(c.place, { house: c.house, size: c.size })),
    },
    angles: {
      ascendant: angle(r.angles.ascendant, 'Ascendant', 'ASC'),
      midheaven: angle(r.angles.midheaven, 'Midheaven', 'MC'),
      descendant: angle(r.angles.descendant, 'Descendant', 'DSC'),
      imumCoeli: angle(r.angles.imumCoeli, 'Imum Coeli', 'IC'),
    },
    aspects: {
      all,
      byBody,
      byType,
      count: all.length,
      summary: {
        conjunctions,
        sextiles,
        squares,
        trines,
        oppositions,
        minor: all.length - conjunctions - sextiles - squares - trines - oppositions,
      },
    },
    patterns: r.patterns,
    summary: r.summary,
  };
}

export {getBodyHouse, houseChange, transitAspects, transitsAt} from './natal-observation.mjs';
