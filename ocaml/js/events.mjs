import * as E from 'celestine/events.js';
export { find as findEclipses } from 'celestine/eclipse.js';
export { lunar_phases as findLunarPhases, seasons as findSeasons } from 'celestine/events.js';
import { observerSite } from './observer.mjs';
import { checkBody } from './catalog.mjs';
export function findSignIngresses(body, start, end, options) {
  return E.ingresses(options?.includeNutation, checkBody(body), start, end);
}
export function findStations(body, start, end, options) {
  return E.stations(options?.includeNutation, checkBody(body), start, end);
}
export function findCrossings(body, targets, start, end, options) {
  checkBody(body);
  if (options?.relativeTo !== undefined) checkBody(options.relativeTo);
  return E.crossings(options?.includeNutation, options?.relativeTo, body, targets, start, end);
}
import { local_solar, local_lunar } from 'celestine/eclipse.js';
export function getSolarEclipseLocal(tt, site) {
  return local_solar(tt, observerSite(site));
}
export function getLunarEclipseLocal(tt, site) {
  return local_lunar(tt, observerSite(site));
}
export { phase_name as moonPhaseName } from 'celestine/events.js';

import { angleOf } from './aspect-bindings.mjs';
function aspectAngle(aspect) {
  const angle = angleOf(aspect);
  if (!Number.isFinite(angle)) throw new RangeError('Invalid aspect');
  return angle;
}
function timingQuery({ moving, target, aspect }, orb) {
  const angle = aspectAngle(aspect);
  if (!Number.isFinite(orb) || orb < 0 || orb > 180) throw new RangeError('Invalid orb');
  const fixed = typeof target !== 'string';
  if (fixed && !Number.isFinite(target?.longitude)) throw new RangeError('Invalid fixed longitude');
  return {
    body: checkBody(moving),
    target_point: fixed ? E.fixed(target.longitude) : E.moving(checkBody(target)),
    angle,
    orb,
  };
}
export function findAspectTimes(query, { start, end, includeNutation }) {
  return E.aspect_times(includeNutation, timingQuery(query, 0), start, end);
}
export function findAspectPasses(queries, { start, end, includeNutation }) {
  return E.aspect_passes(
    includeNutation,
    queries.map((q) => timingQuery(q, q.orb)),
    start,
    end,
  );
}
export function findHouseIngresses(body, division, { start, end, includeNutation }) {
  return E.house_ingresses(includeNutation, division, checkBody(body), start, end);
}
export function findRetrogradePeriods(body, { start, end, includeNutation }) {
  return E.retrograde_periods(includeNutation, checkBody(body), start, end);
}

import { method, anglePolicy } from './progression-method.mjs';
export function findProgressedAspectTimes(m, birth, query, { start, end }) {
  return E.progressed_aspect_times(method(m), birth, timingQuery(query, 0), start, end);
}

function partners(options) {
  const bodies = options?.bodies;
  bodies?.forEach(checkBody);
  return bodies;
}
export function getSignsDuring(start, end, options) {
  return E.signs_during(options?.includeNutation, partners(options), start, end);
}
export function findAscendantSigns(start, end, latitude, longitude, options) {
  return E.ascendant_signs(options?.includeNutation, latitude, longitude, start, end);
}
export function findVoidOfCourseMoon(start, end, options) {
  return E.void_of_course_moon(options?.includeNutation, partners(options), start, end);
}

export function getRetrogradeProgress(periodOrBody, tt, interval) {
  return typeof periodOrBody === 'string'
    ? E.retrograde_progress_at(interval?.includeNutation, interval?.start, interval?.end,
        checkBody(periodOrBody), tt)
    : E.retrograde_progress(periodOrBody, tt);
}

export function findProgressedSignIngresses(m, birth, body, { start, end }) {
  return E.progressed_ingresses(method(m), birth, checkBody(body), start, end);
}
export function findProgressedLunarPhases(m, birth, { start, end }) {
  return E.progressed_lunar_phases(method(m), birth, start, end);
}

import { geometricHorizon, namedHorizon } from 'horizon-bindings';

export function findAltitudeCrossings(body, observer, start, end, horizon = 0) {
  const threshold = typeof horizon === 'number' ? geometricHorizon(horizon) : namedHorizon(horizon);
  return E.altitude_crossings(checkBody(body), observerSite(observer), start, end, threshold);
}

export function findMeridianPassages(body, observer, start, end) {
  return E.meridian_passages(checkBody(body), observerSite(observer), start, end);
}

export function findClosestApproaches(first, second, start, end, observer) {
  return E.closest_approaches(observer === undefined ? undefined : observerSite(observer),
    checkBody(first), checkBody(second), start, end);
}
export function findLunarOccultations(target, observer, start, end) {
  return E.lunar_occultations(checkBody(target), observerSite(observer), start, end);
}

function chartAxis(axis) {
  if (!['ascendant', 'midheaven', 'descendant', 'imumCoeli'].includes(axis))
    throw new RangeError('Unknown chart axis');
  return axis;
}
export function findProgressedAngleIngresses(m, birth, q, { start, end }) {
  return E.progressed_angle_ingresses(method(m), birth, anglePolicy(q.angleMethod),
    chartAxis(q.axis), q.latitude, q.longitude, start, end);
}
export function findProgressedAngleAspectTimes(m, birth, q, { start, end }) {
  return E.progressed_angle_aspects(method(m), birth, anglePolicy(q.angleMethod),
    chartAxis(q.axis), q.latitude, q.longitude, q.natalLongitude, aspectAngle(q.aspect), start, end);
}
