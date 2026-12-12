// Run with Node's --cpu-prof option. Usage: profile-ephemeris.mjs Moon|Ten|Neptune [previous-ephemeris.js]
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const [body, file] = process.argv.slice(2);
if (!['Moon', 'Ten', 'Neptune'].includes(body)) throw Error('Expected Moon, Ten or Neptune');
const api = file ? await import(pathToFileURL(resolve(file))) : await import('celestine/ephemeris');
const bodies = api.DEFAULT_BODIES.slice(0, 10);
const options = { includeSpeed: true };
const score = (point) => point.longitude + point.longitudeSpeed;
const single = body === 'Moon' ? api.getMoonPosition : api.getNeptunePosition;
const one =
  body !== 'Ten'
    ? (date) => score(single(date, options))
    : (date) => {
        let sum = 0;
        for (const point of api.getAllPositions(date, bodies, options).values())
          sum += score(point);
        return sum;
      };
const dates = Array.from({ length: 512 }, (_, i) => 2378497 + i * (146097 / 511));
const n = { Moon: 200000, Ten: 80000, Neptune: 500000 }[body];
let checksum = 0;
for (let i = 0; i < n; i++) checksum += one(dates[i & 511]);
console.log(body, n, checksum);
