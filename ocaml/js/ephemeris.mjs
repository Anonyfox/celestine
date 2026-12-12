import {
  get_position,
  positions_at,
  get_sun_position,
  get_mercury_position,
} from 'celestine/ephemeris.js';
import { opposite } from 'celestine/angular_geometry.js';
export function getSunPosition(tt, options) {
  return get_sun_position(options?.includeSpeed, options?.includeNutation, tt);
}
export function getMercuryPosition(tt, options) {
  return get_mercury_position(options?.includeSpeed, options?.includeNutation, tt);
}
export function atTT(jdTT, options) {
  const at = positions_at(options?.includeSpeed, options?.includeNutation, jdTT);
  return {
    position: (body) => at(checkBody(body)),
    sun: () => at('Sun'),
    mercury: () => at('Mercury'),
  };
}

import { CelestialBody, DEFAULT_BODIES, checkBody } from './catalog.mjs';
export { CelestialBody, DEFAULT_BODIES };
export function getPosition(body, jdTT, options) {
  return planet(checkBody(body), jdTT, options);
}
export function getAllPositions(jdTT, bodies = DEFAULT_BODIES, options) {
  const position = positions_at(options?.includeSpeed, options?.includeNutation, jdTT);
  const result = new Map();
  for (const body of bodies) result.set(body, position(checkBody(body)));
  return result;
}
function planet(body, tt, options) {
  return get_position(options?.includeSpeed, options?.includeNutation, body, tt);
}
const positionOf = (body) => (tt, options) => planet(body, tt, options);
export const getMoonPosition = /* @__PURE__ */ positionOf('Moon');
export const getVenusPosition = /* @__PURE__ */ positionOf('Venus');
export const getMarsPosition = /* @__PURE__ */ positionOf('Mars');
export const getJupiterPosition = /* @__PURE__ */ positionOf('Jupiter');
export const getSaturnPosition = /* @__PURE__ */ positionOf('Saturn');
export const getUranusPosition = /* @__PURE__ */ positionOf('Uranus');
export const getNeptunePosition = /* @__PURE__ */ positionOf('Neptune');
export const getPlutoPosition = /* @__PURE__ */ positionOf('Pluto');
export const getChironPosition = /* @__PURE__ */ positionOf('Chiron');
export const getCeresPosition = /* @__PURE__ */ positionOf('Ceres');
export const getPallasPosition = /* @__PURE__ */ positionOf('Pallas');
export const getJunoPosition = /* @__PURE__ */ positionOf('Juno');
export const getVestaPosition = /* @__PURE__ */ positionOf('Vesta');

function node(body, tt) {
  const { longitude, longitudeSpeed, isRetrograde } = planet(body, tt);
  return {
    northNode: longitude,
    southNode: opposite(longitude),
    speed: longitudeSpeed,
    isRetrograde,
  };
}
function apogee(body, tt) {
  const { longitude, longitudeSpeed, isRetrograde } = planet(body, tt);
  return { longitude, speed: longitudeSpeed, isRetrograde };
}
export function getMeanNode(tt) {
  return node('NorthNode', tt);
}
export function getTrueNode(tt) {
  return node('TrueNorthNode', tt);
}
export { getTrueNode as getNorthNode };
export function getMeanLilith(tt) {
  return apogee('Lilith', tt);
}
export function getTrueLilith(tt) {
  return apogee('TrueLilith', tt);
}
export { getMeanLilith as getLilith };
function meanFrameLongitude(body, tt) {
  return get_position(false, false, body, tt).longitude;
}
export function getMeanNodeLongitude(tt) {
  return meanFrameLongitude('NorthNode', tt);
}
export function getTrueNodeLongitude(tt) {
  return meanFrameLongitude('TrueNorthNode', tt);
}
export function getSouthNodeLongitude(tt) {
  return meanFrameLongitude('TrueSouthNode', tt);
}
export function getMeanLilithLongitude(tt) {
  return meanFrameLongitude('Lilith', tt);
}
export function getTrueLilithLongitude(tt) {
  return meanFrameLongitude('TrueLilith', tt);
}
export function getAllPositionsObject(tt, bodies, options) {
  return Object.fromEntries(getAllPositions(tt, bodies, options));
}

export {
  mean_obliquity as meanObliquity,
  true_obliquity as trueObliquity,
  equatorial as equatorialVector,
  nutation_longitude as nutationInLongitude,
} from 'celestine/frames.js';
export { moon_phase as getMoonPhase } from 'celestine/ephemeris.js';
import { observe as horizontal } from 'celestine/ephemeris.js';
import { observerSite } from './observer.mjs';
export function observeBody(body, tt, site) {
  checkBody(body);
  return horizontal(body, tt, observerSite(site));
}
export { elements as lunarOrbit } from 'celestine/lunar_orbit.js';
import { observer_at } from 'celestine/ephemeris.js';
export function observerAtInstant(instant, site) {
  const at = observer_at(instant, observerSite(site));
  return (body) => at(checkBody(body));
}

import { angular_separation } from 'celestine/ephemeris.js';
export function angularSeparation(first, second, tt, observer) {
  return angular_separation(observer === undefined ? undefined : observerSite(observer),
    checkBody(first), checkBody(second), tt);
}
