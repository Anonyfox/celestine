import { checkBody } from './catalog.mjs';
import { compileConfig, publicAspects } from './aspect-bindings.mjs';
import { body_house, house_change } from 'celestine/natal_observation.js';
export function getBodyHouse(division, body, tt) {
  checkBody(body);
  return body_house(division, body, tt);
}
export { house_change as houseChange };
import { aspects_at, base_orb } from 'celestine/natal_observation.js';
export function transitAspects(tt, bodies, natal, config) {
  for (const b of bodies) checkBody(b);
  return publicAspects(aspects_at(compileConfig(config, base_orb), bodies, natal, tt));
}

import { chart_targets, observe_transits } from 'celestine/natal_observation.js';
import { of_cusps } from 'celestine/houses.js';
import { systemTag } from './house-system.mjs';
export function transitsAt(chart, tt, options) {
  const bodies = options?.bodies;
  if (bodies !== undefined) for (const body of bodies) checkBody(body);
  const targets = chart_targets(
    chart.planets,
    chart.nodes,
    chart.angles.ascendant.longitude,
    chart.angles.midheaven.longitude,
  );
  const { houses, angles } = chart;
  const division = of_cusps(
    systemTag(houses.requested),
    systemTag(houses.system),
    {
      ascendant: angles.ascendant.longitude,
      midheaven: angles.midheaven.longitude,
      descendant: angles.descendant.longitude,
      imumCoeli: angles.imumCoeli.longitude,
    },
    houses.cusps.map((c) => c.longitude),
  );
  const snapshot = observe_transits(
    bodies,
    compileConfig(options?.aspects, base_orb),
    division,
    targets,
    tt,
  );
  publicAspects(snapshot.aspects);
  return snapshot;
}
