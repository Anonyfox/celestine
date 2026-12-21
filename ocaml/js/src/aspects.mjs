// The `aspects` module: thin binding over the Melange output of ocaml/lib/aspects.ml
// (Spec.Aspects). The engine reads the caller's objects and returns the public shapes directly;
// this file maps OCaml's absent values (`undefined`) to the public `null`, fills config defaults
// and builds the constant tables from the engine's own tables.
import {
  angles_are_equal,
  angular_separation,
  apply_out_of_sign_penalty,
  aspect_counts,
  calculate_strength,
  default_orbs,
  definitions,
  detect_aspect,
  detect_grand_cross,
  detect_grand_trine,
  detect_kite,
  detect_mystic_rectangle,
  detect_stellium,
  detect_t_square,
  detect_yod,
  filter_by_body,
  filter_by_type,
  find_all_aspects,
  find_all_matching_aspects,
  find_matching_aspect,
  find_patterns,
  format_aspect,
  format_pattern,
  get_orb,
  is_out_of_sign,
  is_within_orb,
  midpoint as midpoint_,
  norm,
  pattern_counts,
  pattern_keys,
  pattern_names,
  sign_index,
  sign_separation,
  sign_separations,
  signed_angle,
  strongest,
  type_index,
  type_keys,
  type_names,
} from 'celestine-js/aspects.js';

const byType = (f) => Object.fromEntries(type_names.map((t, i) => [t, f(i)]));
// Constant tables: each built inside a pure IIFE so unused ones drop out of a bundle.

export const AspectType = /* @__PURE__ */ (() =>
  Object.fromEntries(type_keys.map((k, i) => [k, type_names[i]])))();
export const PatternType = /* @__PURE__ */ (() =>
  Object.fromEntries(pattern_keys.map((k, i) => [k, pattern_names[i]])))();
export const ALL_ASPECTS = /* @__PURE__ */ (() => type_names.slice())();
export const MAJOR_ASPECTS = /* @__PURE__ */ (() => type_names.slice(0, 5))();
export const MINOR_ASPECTS = /* @__PURE__ */ (() => type_names.slice(5, 11))();
export const KEPLER_ASPECTS = /* @__PURE__ */ (() => type_names.slice(11))();
// OCaml returns absent values as `undefined` (option); the public API has `null`.
const orNull = (x) => (x === undefined ? null : x);
const publicAspect = (a) => {
  if (a !== undefined && a.isApplying === undefined) a.isApplying = null;
  return orNull(a);
};
const publicAspects = (list) => {
  for (const a of list) if (a.isApplying === undefined) a.isApplying = null;
  return list;
};
export const ASPECT_DEFINITIONS = /* @__PURE__ */ (() => byType((i) => definitions[i]))();
export const ASPECT_SIGN_SEPARATIONS = /* @__PURE__ */ (() => byType(sign_separations))();
// main lists the major orbs widest first
export const DEFAULT_ORBS = /* @__PURE__ */ (() =>
  Object.fromEntries(
    [0, 4, 3, 2, 1, 5, 6, 7, 8, 9, 10, 11, 12, 13].map((i) => [type_names[i], default_orbs[i]]),
  ))();

// Angular separation (Spec.Aspects.separation)
export const normalizeAngle = (angle) => norm(angle);
export const angularSeparation = (lon1, lon2) => angular_separation(lon1, lon2);
export const signedAngle = (lon1, lon2) => signed_angle(lon1, lon2);
export const anglesAreEqual = (a1, a2, epsilon = 0.0001) => angles_are_equal(a1, a2, epsilon);
export const midpoint = (lon1, lon2) => midpoint_(lon1, lon2);
export const getSignIndex = (longitude) => sign_index(longitude);
export const signSeparation = (lon1, lon2) => sign_separation(lon1, lon2);

// Orbs and strength
export function getOrb(type, config) {
  const i = type_index(type);
  return i < 0 ? config?.orbs?.[type] : get_orb(i, config ?? undefined);
}
export const calculateStrength = (deviation, orb) => calculate_strength(deviation, orb);
export const isWithinOrb = (separation, angle, orb) => is_within_orb(separation, angle, orb);
export const applyOutOfSignPenalty = (strength, isOutOfSign, penalty) =>
  apply_out_of_sign_penalty(strength, isOutOfSign, penalty);
export const findMatchingAspect = (separation, config) =>
  orNull(find_matching_aspect(separation, config ?? undefined));
export const findAllMatchingAspects = (separation, config) =>
  find_all_matching_aspects(separation, config ?? undefined);
export function createAspectConfig(partial) {
  return {
    aspectTypes: partial?.aspectTypes ?? type_names.slice(0, 5),
    orbs: partial?.orbs ?? {},
    includeOutOfSign: partial?.includeOutOfSign ?? true,
    outOfSignPenalty: partial?.outOfSignPenalty ?? 0,
    minimumStrength: partial?.minimumStrength ?? 0,
    includeApplying: partial?.includeApplying ?? true,
  };
}

// Detection
export const isOutOfSign = (lon1, lon2, type) => is_out_of_sign(lon1, lon2, type);
export const detectAspect = (body1, body2, config) =>
  publicAspect(detect_aspect(body1, body2, config ?? undefined));
export const findAllAspects = (bodies, config) =>
  publicAspects(find_all_aspects(bodies, config ?? undefined));
export function calculateAspects(bodies, config) {
  const effective = createAspectConfig(config);
  const n = bodies.length;
  return {
    aspects: publicAspects(find_all_aspects(bodies, effective)),
    config: effective,
    bodies: bodies.map((b) => b.name),
    pairsChecked: (n * (n - 1)) / 2,
  };
}
export function getAspectSummary(aspects) {
  const c = aspect_counts(aspects);
  return Object.fromEntries(type_names.map((t, i) => [t, c[i]]));
}
export const filterAspectsByType = (aspects, types) =>
  filter_by_type(aspects, Array.isArray(types) ? types : [types]);
export const filterAspectsByBody = (aspects, name) => filter_by_body(aspects, name);
export const getStrongestAspect = (aspects, name) => orNull(strongest(aspects, name));
export const formatAspect = (aspect) =>
  format_aspect(aspect.isApplying === null ? { ...aspect, isApplying: undefined } : aspect);

// Patterns
export const findPatterns = (aspects) => find_patterns(aspects);
export const detectTSquare = (aspects) => detect_t_square(aspects);
export const detectGrandTrine = (aspects) => detect_grand_trine(aspects);
export const detectGrandCross = (aspects) => detect_grand_cross(aspects);
export const detectYod = (aspects) => detect_yod(aspects);
export const detectKite = (aspects) => detect_kite(aspects);
export const detectMysticRectangle = (aspects) => detect_mystic_rectangle(aspects);
export const detectStellium = (aspects) => detect_stellium(aspects);
export function getPatternSummary(patterns) {
  const c = pattern_counts(patterns);
  return Object.fromEntries(pattern_names.map((t, i) => [t, c[i]]));
}
export const formatPattern = (pattern) => format_pattern(pattern);
