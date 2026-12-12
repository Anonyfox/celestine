import * as z from 'celestine/zodiac.js';
export { sign, sign_name as signName, degree_in_sign as degreeInSign } from 'celestine/zodiac.js';
const signs = /* @__PURE__ */ Array.from({ length: 12 }, (_, i) => {
  const s = z.info(i);
  if (s.modernRuler === undefined) delete s.modernRuler;
  return Object.freeze(s);
});
const enumeration = (values) => Object.freeze(Object.fromEntries(values.map((v) => [v, v])));
export const Sign = /* @__PURE__ */ (() =>
  Object.freeze(
    Object.fromEntries(
      signs.flatMap((s) => [
        [s.name, s.sign],
        [s.sign, s.name],
      ]),
    ),
  ))();
export const Element = /* @__PURE__ */ (() => enumeration(signs.map((s) => s.element)))();
export const Modality = /* @__PURE__ */ (() => enumeration(signs.map((s) => s.modality)))();
export const Polarity = /* @__PURE__ */ (() => enumeration(signs.map((s) => s.polarity)))();
export const Planet = /* @__PURE__ */ (() =>
  enumeration(signs.flatMap((s) => [s.ruler, s.traditionalRuler])))();
export const DignityState = /* @__PURE__ */ (() =>
  enumeration(['Domicile', 'Exaltation', 'Peregrine', 'Detriment', 'Fall']))();
function index(i) {
  if (!Number.isInteger(i) || i < 0 || i >= 12) throw new RangeError('Invalid sign');
  return i;
}
export function getSignInfo(i) {
  return signs[index(i)];
}
export function getSignName(i) {
  return getSignInfo(i).name;
}
export function getSignSymbol(i) {
  return getSignInfo(i).symbol;
}
export function eclipticToZodiac(x) {
  if (!Number.isFinite(x)) throw new RangeError('Invalid longitude');
  return z.position(x);
}
export function formatZodiacPosition(p, o) {
  return z.format(o?.includeSeconds, o?.includeSign, o?.useSymbol, o?.decimalDegrees, p);
}
function planet(p) {
  if (!Object.hasOwn(Planet, p)) throw new RangeError('Invalid planet');
  return p;
}
export function getPlanetaryDignity(p, s, d) {
  const result = z.dignity(d, planet(p), index(s));
  if (result.exaltationDegree === undefined) delete result.exaltationDegree;
  return result;
}
export function isRuler(p, s) {
  return z.is_ruler(planet(p), index(s));
}
export function isDetriment(p, s) {
  return z.is_detriment(planet(p), index(s));
}
export function isExalted(p, s) {
  return z.is_exalted(planet(p), index(s));
}
export function isFall(p, s) {
  return z.is_fall(planet(p), index(s));
}

export const SIGN_DATA = /* @__PURE__ */ (() =>
  Object.freeze(Object.fromEntries(signs.map((s) => [s.sign, s]))))();
export const PLANETARY_RULERSHIPS = /* @__PURE__ */ (() =>
  Object.freeze(
    Object.fromEntries(
      Object.values(Planet).map((p) => [
        p,
        Object.freeze(signs.filter((s) => z.is_ruler(p, s.sign)).map((s) => s.sign)),
      ]),
    ),
  ))();
export const EXALTATIONS = /* @__PURE__ */ (() =>
  Object.freeze(
    Object.fromEntries(
      Object.values(Planet).map((p) => {
        const entry = z.exaltation(p);
        return [
          p,
          entry === undefined ? undefined : Object.freeze({ sign: entry[0], degree: entry[1] }),
        ];
      }),
    ),
  ))();
export const PLANET_SYMBOLS = /* @__PURE__ */ (() =>
  Object.freeze(Object.fromEntries(Object.values(Planet).map((p) => [p, z.planet_symbol(p)]))))();
export const DIGNITY_STRENGTH = /* @__PURE__ */ (() =>
  Object.freeze(
    Object.fromEntries(
      Object.values(DignityState).map((s) => [s.toUpperCase(), z.dignity_strength(s)]),
    ),
  ))();
