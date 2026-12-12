import assert from 'node:assert/strict';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { build } from 'esbuild';
import { gzipSync } from 'fflate';
import { withMainBuild } from './main-build.mjs';

const horizonEntries = ['findAltitudeCrossings', 'findMeridianPassages'];
const approachEntries = ['findClosestApproaches', 'findLunarOccultations'];
const angleEntries = ['findProgressedAngleIngresses', 'findProgressedAngleAspectTimes'];
const limits = {
  original: [261614, 179907],
  findAltitudeCrossings: [229821, 166893],
  findMeridianPassages: [226689, 165471],
  beforeApproaches: [266177, 181694],
  beforeAngles: [271180, 183562],
  '*': [275311, 185114],
  findProgressedAngleIngresses: [27030, 12571],
  findProgressedAngleAspectTimes: [27560, 12768],
  findClosestApproaches: [228773, 166255],
  findLunarOccultations: [232018, 167697],
  findStations: [225980, 165160],
  findAspectTimes: [232965, 167912],
  findAspectPasses: [235599, 169024],
};
export async function size(name, path) {
  const spec = name === '*' ? '*' : '{' + name + '}';
  const result = await build({
    stdin: {
      contents: `export ${spec} from ${JSON.stringify(path)}`,
      resolveDir: fileURLToPath(new URL('.', import.meta.url)),
    },
    bundle: true,
    minify: true,
    write: false,
    platform: 'neutral',
    format: 'esm',
    conditions: ['import'],
  });
  const bytes = result.outputFiles[0].contents;
  return [bytes.length, gzipSync(bytes, { level: 9, mtime: 0 }).length];
}
export async function rewriteSizes() {
  const out = {};
  const beforeAngles = Object.keys(await import('celestine/events')).filter(name => !angleEntries.includes(name));
  const previous = beforeAngles.filter(name => !approachEntries.includes(name));
  const exports = {
    beforeAngles: beforeAngles.join(', '),
    original: previous.filter(name => !horizonEntries.includes(name)).join(', '),
    beforeApproaches: previous.join(', '),
  };
  for (const [name, [min, gzip]] of Object.entries(limits)) {
    const measured = await size(exports[name] ?? name, 'celestine/events');
    assert.ok(
      measured[0] <= min && measured[1] <= gzip,
      name + ' exceeds event size budget: ' + measured,
    );
    out[name] = measured;
  }
  return out;
}
if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const rewrite = await rewriteSizes();
  await withMainBuild(async (dir, sha) => {
    console.log(sha.slice(0, 12), 'main min/gzip, rewrite min/gzip (bytes)');
    for (const [name, bytes] of Object.entries(rewrite)) {
      if (['original','beforeApproaches','beforeAngles',...horizonEntries,...approachEntries,...angleEntries].includes(name)) {
        console.log(name, 'rewrite', ...bytes);
        continue;
      }
      const current = name === 'findAspectPasses' ? 'findTransitPasses' : name;
      console.log(name, ...(await size(current, join(dir, 'dist/events/index.js'))), ...bytes);
    }
  });
}
