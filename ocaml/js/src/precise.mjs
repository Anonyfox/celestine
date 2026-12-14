// celestine/precise: main's opt-in subpath for the small bodies (compatibility). The ephemeris's
// small bodies are the precise ones now (module 5); this subpath re-exports them.
export { getCeresPosition, getChironPosition, getJunoPosition, getPallasPosition, getVestaPosition } from './ephemeris.mjs';
import { domain_at, body_names } from 'celestine/ephemeris.js';
/** The span (TT Julian Dates) of the small bodies. */
export const PRECISE_RANGE = /* @__PURE__ */ (() => {
  const [start, end] = domain_at(body_names.indexOf('Chiron'));
  return Object.freeze({ startJD: start, endJD: end });
})();
