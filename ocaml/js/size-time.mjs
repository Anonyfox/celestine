// Bundle public consumer imports exactly as a neutral-platform application would.
import assert from 'node:assert/strict';
import { fileURLToPath } from 'node:url';
import { build } from 'esbuild';
import { gzipSync } from 'fflate';

const newExports = ['zoneFromTZif', 'localDayToUT'];
const time = await import('celestine/time');
for (const name of newExports) assert.equal(typeof time[name], 'function');
const original = Object.keys(time)
  .filter((name) => !newExports.includes(name))
  .join(', ');
const budgets = {
  original: [7816, 3667],
  '*': [14780, 6664],
  zoneFromTZif: [6906, 2985],
  localDayToUT: [2170, 1171],
  toJulianDate: [414, 291],
  greenwichMeanSiderealTime: [247, 199],
  deltaTAt: [1955, 983],
  validateCalendarDateTime: [1295, 699],
};
for (const [name, [minLimit, gzipLimit]] of Object.entries(budgets)) {
  const spec = name === '*' ? '*' : '{ ' + (name === 'original' ? original : name) + ' }';
  const result = await build({
    stdin: {
      contents: `export ${spec} from 'celestine/time'`,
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
  const gzipBytes = gzipSync(bytes, { level: 9, mtime: 0 }).length;
  console.log(`${name}: ${bytes.length} minified, ${gzipBytes} gzip bytes`);
  assert.ok(
    bytes.length <= minLimit && gzipBytes <= gzipLimit,
    `${name} exceeds its ${minLimit} minified / ${gzipLimit} gzip byte budget`,
  );
}
