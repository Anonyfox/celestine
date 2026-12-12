export {
  AspectType,
  aspectDefinitions,
  calculateAspects,
  detectAspect,
  findAllAspects,
  findAspectsBetween,
} from './aspect-bindings.mjs';
import { patterns, pattern_name } from 'celestine/aspect_patterns.js';
export const detectGrandCross = (xs) => patterns('GrandCross', xs);
export const detectKite = (xs) => patterns('Kite', xs);
export const detectMysticRectangle = (xs) => patterns('MysticRectangle', xs);
export const detectGrandTrine = (xs) => patterns('GrandTrine', xs);
export const detectTSquare = (xs) => patterns('TSquare', xs);
export const detectYod = (xs) => patterns('Yod', xs);
export const detectStellium = (xs) => patterns('Stellium', xs);
const tags = ['GrandCross', 'Kite', 'MysticRectangle', 'GrandTrine', 'TSquare', 'Yod', 'Stellium'];
export const PatternType = Object.freeze(Object.fromEntries(tags.map((t) => [t, pattern_name(t)])));
export function findPatterns(xs) {
  return patterns(undefined, xs);
}
import { iter_groups } from 'celestine/aspect_analysis.js';
export {
  signed_angle as signedAngle,
  separation as angularSeparation,
  midpoint,
} from 'celestine/aspect_analysis.js';
export function indexAspects(aspects) {
  const byBody = new Map(),
    byType = new Map();
  const collect = (groups) => (key, edge) => {
    const bucket = groups.get(key);
    if (bucket) bucket.push(edge);
    else groups.set(key, [edge]);
  };
  iter_groups(collect(byBody), collect(byType), aspects);
  return { byBody, byType };
}
export { findMatchingAspects, aspectMatcher } from './aspect-bindings.mjs';
