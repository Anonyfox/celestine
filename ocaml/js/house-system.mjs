import { systems } from 'celestine/houses.js';
export const publicTag = (s) => (s === 'whole_sign' ? 'whole-sign' : s);
const tags = systems();
export const houseSystems = Object.freeze(tags.map(publicTag));
export function systemTag(system) {
  const i = houseSystems.indexOf(system);
  if (i < 0) throw new RangeError('Unknown house system: ' + system);
  return tags[i];
}
export function publicDivision(d) {
  // The kernel allocates a fresh division for every call.
  d.requested = publicTag(d.requested);
  d.system = publicTag(d.system);
  return d;
}
