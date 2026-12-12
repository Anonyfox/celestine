// Bundles the Melange output into dist/<entry>.js (ESM, shared chunks) and dist/<entry>.cjs.
import { execFileSync } from 'node:child_process';
import { rm } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { build } from 'esbuild';
import { entries } from './entries.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const root = resolve(here, '../..');
execFileSync('dune', ['build', '@melange'], { cwd: root, stdio: 'inherit' });
const generated = resolve(root, '_build/default/ocaml/js/generated');

const melange = {
  name: 'melange',
  setup(b) {
    b.onResolve({ filter: /^(celestine|melange|melange\.js)\// }, (a) => ({
      path: resolve(generated, 'node_modules', a.path),
    }));
  },
};
const entryPoints = Object.fromEntries(
  Object.entries(entries).map(([name, mod]) => [name, resolve(generated, 'ocaml/js', `${mod}.js`)]),
);
const common = { bundle: true, platform: 'neutral', target: 'es2020', plugins: [melange], logLevel: 'warning' };

const dist = resolve(here, 'dist');
await rm(dist, { recursive: true, force: true });
await build({ ...common, entryPoints, outdir: dist, format: 'esm', splitting: true, chunkNames: 'internal/[hash]' });
for (const [name, path] of Object.entries(entryPoints)) {
  await build({ ...common, entryPoints: [path], outfile: resolve(dist, `${name}.cjs`), format: 'cjs' });
}
