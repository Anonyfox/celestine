import { angles, at_ut, frame, divide, all, house_of } from 'celestine/houses.js';
import { houseSystems, systemTag, publicDivision } from './house-system.mjs';
export { houseSystems };
export function houseAngles(ut, { latitude, longitude }) {
  return angles(latitude, longitude, ut);
}
export function calculateHouses(ut, { latitude, longitude }, system = 'placidus') {
  return publicDivision(divide(at_ut(latitude, longitude, ut), systemTag(system)));
}
export function calculateMultipleSystems(ut, { latitude, longitude }) {
  const f = at_ut(latitude, longitude, ut);
  return all(f).map(publicDivision);
}
export function housesFromSidereal(armc, latitude, obliquity, system = 'placidus') {
  return publicDivision(divide(frame(armc, latitude, obliquity), systemTag(system)));
}
export { house_of as getHousePosition };
import { at_scales, cusp_width } from 'celestine/houses.js';
export function cuspWidth(division, house) {
  if (!Number.isInteger(house)) throw new RangeError('expected integer house');
  return cusp_width(division, house);
}
export function housesAtInstant({ ut, tt }, { latitude, longitude }, system = 'placidus') {
  return publicDivision(divide(at_scales(latitude, longitude, ut, tt), systemTag(system)));
}
