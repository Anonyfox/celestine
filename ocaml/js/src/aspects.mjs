// The `aspects` module: thin binding over the Melange output of ocaml/lib/aspects.ml
// (Spec.Aspects). The engine reads the caller's objects and returns the public shapes directly;
// this file passes JS `null` (which OCaml cannot spell), fills config defaults and builds the
// constant tables from the engine's own tables.
import {
  angles_are_equal,
  angular_separation,
  apply_out_of_sign_penalty,
  aspect_counts,
  calculate_strength,
  angles,
  default_orbs,
  display_names,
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
  harmonics,
  is_out_of_sign,
  is_within_orb,
  midpoint as midpoint_,
  natures,
  norm,
  pattern_keys,
  pattern_names,
  pattern_counts,
  sign_index,
  sign_separation,
  sign_separations,
  signed_angle,
  strongest_index,
  symbols,
  type_index,
  type_keys,
  type_names,
} from 'celestine/aspects.js';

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
const definitions = /* @__PURE__ */ (() =>
  type_names.map((type, i) => ({
    type,
    angle: angles[i],
    symbol: symbols[i],
    defaultOrb: default_orbs[i],
    classification: i < 5 ? 'major' : 'minor',
    nature: natures[i],
    name: display_names[i],
    harmonic: i === 0 ? Infinity : harmonics[i],
  })))();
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
  find_matching_aspect(null, definitions, separation, config ?? undefined);
export const findAllMatchingAspects = (separation, config) =>
  find_all_matching_aspects(definitions, separation, config ?? undefined);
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
  detect_aspect(null, body1, body2, config ?? undefined);
export const findAllAspects = (bodies, config) =>
  find_all_aspects(null, bodies, config ?? undefined);
export function calculateAspects(bodies, config) {
  const effective = createAspectConfig(config);
  const n = bodies.length;
  return {
    aspects: find_all_aspects(null, bodies, effective),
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
export function getStrongestAspect(aspects, name) {
  const i = strongest_index(aspects, name);
  return i < 0 ? null : aspects[i];
}
export const formatAspect = (aspect) => format_aspect(null, aspect);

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
