import { build } from 'esbuild';
import assert from 'node:assert/strict';
import { gzipSync } from 'fflate';
import { fileURLToPath } from 'node:url';
const limits = {
  '*': [8294, 3605],
  '{calculateHouses}': [7097, 3141],
  '{getHousePosition}': [941, 574],
};
for (const dir of process.argv.includes('--main') ? ['../..', '.'] : ['.'])
  for (const spec of ['*', '{calculateHouses}', '{getHousePosition}']) {
    const b = await build({
      stdin: {
        contents: `export ${spec} from 'celestine/houses'`,
        resolveDir: fileURLToPath(new URL(dir, import.meta.url)),
      },
      format: 'esm',
      platform: 'neutral',
      bundle: true,
      minify: true,
      write: false,
      logLevel: 'silent',
    });
    const o = b.outputFiles[0],
      gzip = gzipSync(o.contents, { level: 9, mtime: 0 }).length;
    console.log(dir === '.' ? 'rewrite' : 'main', spec, o.contents.length, gzip);
    if (dir === '.') {
      const [minLimit, gzipLimit] = limits[spec];
      assert.ok(
        o.contents.length <= minLimit && gzip <= gzipLimit,
        'Houses consumer exceeds its size budget',
      );
      const api = await import(
        'data:text/javascript;base64,' + Buffer.from(o.contents).toString('base64')
      );
      if (api.calculateHouses)
        assert.equal(
          api.calculateHouses(2451545, { latitude: 45, longitude: 10 }).cusps.length,
          12,
        );
    }
    assert.ok(!o.text.includes('440250710'), 'Mercury coefficients reached houses');
  }
