import { all, defaults } from 'celestine/body_catalog.js';
// Melange emits the body variants as their public string names.
const bodies = /* @__PURE__ */ all();
export const CelestialBody = /* @__PURE__ */ (() =>
  Object.freeze(Object.fromEntries(bodies.map((b) => [b, b]))))();
export const DEFAULT_BODIES = /* @__PURE__ */ (() => Object.freeze(defaults()))();

export function checkBody(body) {
  if (bodies.includes(body)) return body;
  throw new RangeError('Unknown celestial body: ' + body);
}
