import { symbolic_date, target_date, positions, lunar_phase } from 'celestine/progressions.js';
import { checkBody } from './catalog.mjs';
import { method, anglePolicy } from './progression-method.mjs';
export function symbolicDate(m, birth, target) {
  return symbolic_date(method(m), birth, target);
}
export function targetDate(m, birth, symbolicUT) {
  return target_date(method(m), birth, symbolicUT);
}
export function getProgressedPositions(m, birth, target, bodies) {
  for (const body of bodies) checkBody(body);
  return positions(method(m), birth, target, bodies);
}
export function getProgressedMoonPhase(m, birth, target) {
  return lunar_phase(method(m), birth, target);
}
import { toJulianDate } from './time.mjs';
export function getProgressedBodyFromDates(m, body, birth, target) {
  return getProgressedPositions(
    m,
    toJulianDate({ second: 0, ...birth }),
    toJulianDate({ hour: 12, minute: 0, second: 0, ...target }),
    [body],
  )[0];
}
import { aspects_at, base_orb } from 'celestine/progressions.js';
import { compileConfig, publicAspects } from './aspect-bindings.mjs';
export function progressedAspects(m, birth, target, bodies, relation = 'natal', config) {
  if (relation !== 'natal' && relation !== 'progressed')
    throw new RangeError('Unknown progression relation');
  for (const b of bodies) checkBody(b);
  return publicAspects(
    aspects_at(
      compileConfig(config, base_orb),
      relation === 'progressed',
      method(m),
      birth,
      target,
      bodies,
    ),
  );
}

import { prepare } from 'celestine/progressions.js';
import { default_bodies } from 'celestine/progressions.js';
const defaultBodies = /* @__PURE__ */ default_bodies();
import { publicDivision, systemTag } from './house-system.mjs';
export function prepareProgression(birth, { latitude, longitude }, options = {}) {
  const {
    method: m = 'Secondary',
    angleMethod = 'solar-arc',
    houseSystem = 'placidus',
    bodies = defaultBodies,
    aspects,
  } = options;
  for (const body of bodies) checkBody(body);
  const calculate = prepare(
    compileConfig(aspects, base_orb),
    anglePolicy(angleMethod),
    systemTag(houseSystem),
    latitude,
    longitude,
    method(m),
    birth,
    bodies,
  );
  return (target) => {
    const c = calculate(target);
    c.angleMethod = angleMethod;
    publicDivision(c.natalHouses);
    publicAspects(c.natalAspects);
    publicAspects(c.progressedAspects);
    return c;
  };
}
export function calculateProgression(birth, target, site, options) {
  return prepareProgression(birth, site, options)(target);
}
