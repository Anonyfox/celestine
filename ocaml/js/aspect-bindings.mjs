import {
  catalogue,
  definition,
  config,
  default as standard,
  detect,
  within,
  between,
} from 'celestine/aspect_kernel.js';
const definitions = /* @__PURE__ */ catalogue();
export const angleOf = (aspect) => typeof aspect === 'number' ? aspect : definitions.find(d => d.name === aspect)?.angle;
export const aspectDefinitions = /* @__PURE__ */ (() =>
  Object.freeze(
    definitions.map(({ name, angle, symbol, defaultOrb }) =>
      Object.freeze({ type: name, angle, symbol, defaultOrb }),
    ),
  ))();
const key = (s) =>
  s
    .split('-')
    .map((x) => x[0].toUpperCase() + x.slice(1))
    .join('');
export const AspectType = /* @__PURE__ */ (() =>
  Object.freeze(Object.fromEntries(definitions.map((d) => [key(d.name), d.name]))))();
const byName = /* @__PURE__ */ (() => new Map(definitions.map((d) => [d.name, d])))();
const major = /* @__PURE__ */ (() => Object.freeze(standard.rules.map((d) => d.name)))();
function settings(c) {
  return {
    aspectTypes: c?.aspectTypes ?? major,
    orbs: c?.orbs ?? {},
    includeOutOfSign: c?.includeOutOfSign ?? standard.include_out_of_sign,
    outOfSignPenalty: c?.outOfSignPenalty ?? standard.penalty,
    minimumStrength: c?.minimumStrength ?? standard.minimum,
    includeApplying: c?.includeApplying ?? standard.include_applying,
  };
}
export function compileConfig(c, baseOrb) {
  if (c == null) return baseOrb ? undefined : standard;
  const kinds = c.aspectTypes?.map((name) => {
    const d = byName.get(name);
    if (!d) throw new RangeError('Unknown aspect: ' + name);
    return d.kind;
  });
  return config(
    kinds,
    (kind) => {
      const d = definition(kind);
      return c.orbs?.[d.name] ?? (baseOrb ? baseOrb(kind) : d.defaultOrb);
    },
    c.includeOutOfSign ?? undefined,
    c.outOfSignPenalty ?? undefined,
    c.minimumStrength ?? undefined,
    c.includeApplying ?? undefined,
  );
}
export function publicAspects(xs) {
  for (const x of xs) x.isApplying ??= null;
  return xs;
}
export function detectAspect(a, b, c) {
  const x = detect(compileConfig(c), a, b);
  if (!x) return null;
  x.isApplying ??= null;
  return x;
}
export function findAllAspects(bs, c) {
  return publicAspects(within(compileConfig(c), bs));
}
export function findAspectsBetween(left, right, c) {
  return publicAspects(between(compileConfig(c), left, right));
}
export function calculateAspects(bs, c) {
  return {
    aspects: findAllAspects(bs, c),
    config: settings(c),
    bodies: bs.map((b) => b.name),
    pairsChecked: (bs.length * (bs.length - 1)) / 2,
  };
}
import { matching } from 'celestine/aspect_kernel.js';
function candidates(c, separation) {
  return matching(c, separation).map(({ rule, deviation }) => ({
    type: rule.name,
    angle: rule.angle,
    orb: rule.defaultOrb,
    deviation,
  }));
}
export function findMatchingAspects(separation, config) {
  return candidates(compileConfig(config), separation);
}
export function aspectMatcher(config) {
  const c = compileConfig(config);
  return Object.freeze({
    within: (bodies) => publicAspects(within(c, bodies)),
    between: (left, right) => publicAspects(between(c, left, right)),
    matching: (separation) => candidates(c, separation),
  });
}
export { major as defaultMajorTypes };
