// celestine/houses: thin binding over the Melange output of ocaml/lib/houses.ml (Spec.Houses).
// Main's signatures: angles from local sidereal time, obliquity and latitude (degrees); the
// quadrant systems from (ascendant, midheaven, latitude, obliquity).
import { angles, ascendant } from 'celestine/houses.js';

const pole = (latitude) => {
  if (Math.abs(latitude) >= 90)
    throw new Error(
      'Ascendant is undefined at the exact poles (latitude = ±90°). All ecliptic degrees rise and set simultaneously.',
    );
};

export function calculateAscendant(lst, obliquity, latitude) {
  pole(latitude);
  return ascendant(lst, obliquity, latitude);
}

export function calculateAngles(lst, obliquity, latitude) {
  pole(latitude);
  return angles(lst, obliquity, latitude);
}

export {
  campanus as campanusHouses,
  equal as equalHouses,
  koch as kochHouses,
  midheaven as calculateMidheaven,
  placidus as placidusHouses,
  porphyry as porphyryHouses,
  regiomontanus as regiomontanusHouses,
  whole_sign as wholeSignHouses,
} from 'celestine/houses.js';

// Mean obliquity of the ecliptic (degrees), derived in module 4 (Spec.Frames): main's names.
export { mean_obliquity as obliquityOfEcliptic, mean_obliquity_t as meanObliquity } from 'celestine/frames.js';
