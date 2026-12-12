// Bundle the published import as a neutral-platform ESM consumer.
// --main also measures the root TypeScript package (run npm run build first).
import { build } from 'esbuild';
import assert from 'node:assert/strict';
import { gzipSync } from 'fflate';
import { fileURLToPath } from 'node:url';

const limits = {
  getSunPosition: [11998, 6175],
  getMercuryPosition: [8882, 4455],
  atTT: [220944, 162452],
};
for (const [name, [minLimit, gzipLimit]] of Object.entries(limits)) {
  for (const dir of process.argv.includes('--main') && name !== 'atTT' ? ['../..', '.'] : ['.']) {
    const result = await build({
      stdin: {
        contents: `export { ${name} } from 'celestine/ephemeris'`,
        resolveDir: fileURLToPath(new URL(dir, import.meta.url)),
      },
      bundle: true,
      minify: true,
      platform: 'neutral',
      format: 'esm',
      write: false,
    });
    const output = result.outputFiles[0];
    const gzip = gzipSync(output.contents, { level: 9, mtime: 0 }).length;
    console.log(
      name,
      dir === '.' ? 'rewrite' : 'main',
      output.contents.length,
      'minified,',
      gzip,
      'gzip bytes',
    );
    if (dir === '.') {
      const consumer = await import(
        'data:text/javascript;base64,' + Buffer.from(output.contents).toString('base64')
      );
      const value = consumer[name](2451545);
      const position = name === 'atTT' ? value.position('Vesta') : value;
      assert.ok(position.longitude >= 0 && position.longitude < 360 && position.distance > 0);
      assert.equal(
        output.text.includes('440250710'),
        name !== 'getSunPosition',
        'Mercury coefficient isolation',
      );
      assert.ok(
        output.contents.length <= minLimit && gzip <= gzipLimit,
        'Ephemeris import exceeds size budget',
      );
    }
  }
}

const { size } = await import('./size-event-timing.mjs');
const previous = Object.keys(await import('celestine/ephemeris')).filter(name => name !== 'angularSeparation');
for (const [label, names, minLimit, gzipLimit] of [
  ['Previous ephemeris', previous.join(', '), 229430, 166227],
  ['angularSeparation', 'angularSeparation', 225459, 164719],
  ['Complete ephemeris', '*', 230239, 166546],
]) {
  const [min, gzip] = await size(names, 'celestine/ephemeris');
  console.log(label, min, 'minified,', gzip, 'gzip bytes');
  assert.ok(min <= minLimit && gzip <= gzipLimit, label + ' exceeds its size budget');
}
