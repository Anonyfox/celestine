// node --cpu-prof ocaml/js/profile-barycentric.mjs [path/to/old/ephemeris.js]
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
const { getAllPositions, DEFAULT_BODIES } = await import(
  process.argv[2] ? pathToFileURL(resolve(process.argv[2])).href : './dist/ephemeris.js'
);
const ten = DEFAULT_BODIES.slice(0, 10),
  options = { includeSpeed: false };
let sum = 0;
for (let i = 0; i < 60000; i++)
  sum += getAllPositions(2378497 + ((i % 512) * 146097) / 511, ten, options).get('Mars').longitude;
console.log(sum);
