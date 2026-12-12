// Run from the repository with node --import tsx ocaml/gen/barycentric/diagnose.mjs.
import { readFileSync } from 'node:fs';
import { earthHeliocentricPosition } from '../../../src/ephemeris/planets/precision.ts';
import * as venus from '../../../src/ephemeris/planets/venus.ts';
import * as mars from '../../../src/ephemeris/planets/mars.ts';

const { geometry } = JSON.parse(
  readFileSync(new URL('../../test/accuracy/barycentric.json', import.meta.url)),
);
console.log(
  'Body JD(TT) legacy minus Horizons geometric longitude (arcsec), latitude (arcsec), radius (km)',
);
for (const [body, { rows }] of Object.entries(geometry)) {
  for (const [t, l, b, r] of rows) {
    const tau = (t - 2451545) / 365250;
    const mod = body === 'Venus' ? venus : mars;
    const [lon, lat, au] =
      body === 'Earth'
        ? (({ longitude, latitude, distance }) => [longitude, latitude, distance])(
            earthHeliocentricPosition(tau),
          )
        : ['Longitude', 'Latitude', 'Distance'].map((k) =>
            mod[body.toLowerCase() + 'Heliocentric' + k](tau),
          );
    console.log(
      body,
      t,
      ((((((lon * 180) / Math.PI - l) % 360) + 540) % 360) - 180) * 3600,
      ((lat * 180) / Math.PI - b) * 3600,
      (au - r) * 149597870.7,
    );
  }
}
