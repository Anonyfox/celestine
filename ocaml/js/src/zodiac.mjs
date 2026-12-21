// The `zodiac` module: thin binding over the Melange output of ocaml/lib/zodiac.ml (Spec.Zodiac).
// The engine returns the public object shapes directly; this file adds input validation,
// the enum objects and the constant tables, all built from the engine's own tables.
import {
  ecliptic_to_zodiac,
  element,
  element_names,
  exaltation_degree,
  exaltation_sign,
  format_position,
  is_detriment,
  is_exalted,
  is_fall,
  is_ruler,
  modality,
  modality_names,
  planet_index,
  planet_names,
  planet_symbols,
  planetary_dignity,
  polarity,
  polarity_names,
  rulerships,
  sign_names,
  sign_ruler,
  sign_symbols,
  sign_traditional_ruler,
  state_names,
  state_strength,
} from 'celestine-js/zodiac.js';

const named = (names) => Object.fromEntries(names.map((n) => [n, n]));
const byPlanet = (f) => Object.fromEntries(planet_names.map((p, i) => [p, f(i)]));

/** Numeric enum with reverse mapping, as TypeScript emits it. */
export const Sign = /* @__PURE__ */ (() => {
  const s = {};
  sign_names.forEach((n, i) => {
    s[n] = i;
    s[i] = n;
  });
  return s;
})();
// Constant tables: each built inside a pure IIFE so unused ones drop out of a bundle.
export const Element = /* @__PURE__ */ (() => named(element_names))();
export const Modality = /* @__PURE__ */ (() => named(modality_names))();
export const Polarity = /* @__PURE__ */ (() => named(polarity_names))();
export const Planet = /* @__PURE__ */ (() => named(planet_names))();
export const DignityState = /* @__PURE__ */ (() => named(state_names))();

export const SIGN_DATA = /* @__PURE__ */ (() =>
  Object.fromEntries(
    sign_names.map((name, sign) => {
      const ruler = planet_names[sign_ruler[sign]];
      const traditionalRuler = planet_names[sign_traditional_ruler[sign]];
      return [
        sign,
        {
          sign,
          name,
          symbol: sign_symbols[sign],
          element: element(sign),
          modality: modality(sign),
          polarity: polarity(sign),
          ruler,
          traditionalRuler,
          ...(ruler === traditionalRuler ? {} : { modernRuler: ruler }),
          startDegree: sign * 30,
          endDegree: (sign + 1) * 30,
        },
      ];
    }),
  ))();
export const PLANETARY_RULERSHIPS = /* @__PURE__ */ (() => byPlanet((i) => [...rulerships[i]]))();
export const EXALTATIONS = /* @__PURE__ */ (() =>
  byPlanet((i) =>
    exaltation_sign[i] < 0 ? undefined : { sign: exaltation_sign[i], degree: exaltation_degree[i] },
  ))();
export const PLANET_SYMBOLS = /* @__PURE__ */ (() => byPlanet((i) => planet_symbols[i]))();
export const DIGNITY_STRENGTH = /* @__PURE__ */ (() =>
  Object.fromEntries(state_names.map((n, i) => [n.toUpperCase(), state_strength[i]])))();

/** Sign, degree/minute/second and `D°MM'SS" Sign` of an ecliptic longitude (any finite value). */
export function eclipticToZodiac(longitude) {
  if (typeof longitude !== 'number' || !Number.isFinite(longitude))
    throw new TypeError('longitude must be a finite number');
  return ecliptic_to_zodiac(longitude);
}

export function formatZodiacPosition(position, options) {
  return format_position(position, options);
}

export function getSignInfo(sign) {
  if (!Number.isInteger(sign) || sign < 0 || sign > 11)
    throw new RangeError(`sign must be an integer 0–11 (got ${sign})`);
  return SIGN_DATA[sign];
}

export function getSignName(sign) {
  return getSignInfo(sign).name;
}

export function getSignSymbol(sign) {
  return getSignInfo(sign).symbol;
}

const planet = (name) => {
  const p = planet_index(name);
  if (p < 0) throw new RangeError(`unknown planet: ${name}`);
  return p;
};

export function getPlanetaryDignity(name, sign, degree) {
  const p = planet(name);
  const d = planetary_dignity(name, p, sign, degree);
  if (d.state === 'Exaltation') d.exaltationDegree = exaltation_degree[p];
  return d;
}

export const isRuler = (name, sign) => is_ruler(planet(name), sign);
export const isDetriment = (name, sign) => is_detriment(planet(name), sign);
export const isExalted = (name, sign) => {
  const p = planet_index(name);
  return p >= 0 && is_exalted(p, sign);
};
export const isFall = (name, sign) => {
  const p = planet_index(name);
  return p >= 0 && is_fall(p, sign);
};
