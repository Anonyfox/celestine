import { build } from 'esbuild';
import { gzipSync } from 'fflate';
import { fileURLToPath } from 'node:url';
import { join } from 'node:path';
import { withMainBuild } from './main-build.mjs';
import assert from 'node:assert/strict';
async function measure(dir, entry, label) {
  const {
    outputFiles: [o],
  } = await build({
    stdin: { contents: `export {calculateChart} from ${JSON.stringify(entry)}`, resolveDir: dir },
    bundle: true,
    minify: true,
    format: 'esm',
    platform: 'neutral',
    write: false,
    logLevel: 'silent',
  });
  const gz = gzipSync(o.contents, { level: 9, mtime: 0 }).length;
  const { calculateChart } = await import(
    'data:text/javascript;base64,' + Buffer.from(o.contents).toString('base64')
  );
  assert.equal(
    calculateChart({
      year: 2000,
      month: 1,
      day: 1,
      hour: 12,
      minute: 0,
      timezone: 0,
      latitude: 0,
      longitude: 0,
    }).planets.length,
    15,
  );
  console.log(label, 'minified/gzip', o.contents.length, gz);
  return [o.contents.length, gz];
}
await withMainBuild((dir) => measure(dir, join(dir, 'dist/chart/index.js'), 'main'));
export const size = await measure(
  fileURLToPath(new URL('.', import.meta.url)),
  'celestine/chart',
  'rewrite',
);
