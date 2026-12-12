import { fileURLToPath } from 'node:url';
import { build } from 'esbuild';
import { gzipSync } from 'fflate';
for (const name of ['getSunPosition', 'getMercuryPosition', 'atTT', '*']) {
  const b = await build({
    stdin: {
      contents: `export ${name === '*' ? '*' : '{' + name + '}'} from 'celestine/ephemeris'`,
      resolveDir: fileURLToPath(new URL('.', import.meta.url)),
    },
    bundle: true,
    format: 'esm',
    platform: 'neutral',
    minify: true,
    write: false,
    logLevel: 'silent',
  });
  const o = b.outputFiles[0].contents;
  console.log(name, o.length, gzipSync(o, { level: 9, mtime: 0 }).length);
}
