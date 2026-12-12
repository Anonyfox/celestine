// Sends only public ephemeris outputs to the independent Python scorer.
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';
const { getMoonPosition, observerAtInstant, observeBody } = await import(
  pathToFileURL(join(process.argv[2], 'ephemeris.js'))
);
const { toUT } = await import(pathToFileURL(join(process.argv[2], 'time.js')));
const { tt, ut, sites } = JSON.parse(readFileSync(0, 'utf8'));
const geo = [], topo = [];
const degrees = 180 / Math.PI;
for (const [i, jd] of tt.entries()) {
  const p = getMoonPosition(jd, { includeSpeed: false, includeNutation: false });
  geo.push([p.longitude, p.latitude, p.distance]);
  const instant = { tt: jd, ut: ut[i], deltaTSeconds: (jd - ut[i]) * 86400 };
  topo.push(sites.map(site => {
    const shared = observerAtInstant(instant, site)('Moon');
    const ordinary = observeBody('Moon', jd, site);
    const { x, y, z } = shared.vector;
    return [
      Math.atan2(y, x) * degrees, Math.atan2(z, Math.hypot(x, y)) * degrees,
      shared.azimuth, shared.altitude, ordinary.azimuth, ordinary.altitude,
    ];
  }));
}
console.log(JSON.stringify({ geo, topo, ut: tt.map(toUT) }));
