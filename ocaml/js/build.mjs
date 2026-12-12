// Builds ocaml/js/dist from the Melange output: one self-contained bundle per public subpath,
// dist/<entry>.js (ESM) and dist/<entry>.cjs, plus the hand-written <entry>.d.ts / .d.cts.
// No internal module graph, no chunks: a consumer imports `celestine/<entry>` and nothing else.
import { execFileSync } from 'node:child_process';
import { copyFile, rm } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { build } from 'esbuild';
import { entries } from './entries.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const root = resolve(here, '../..');
execFileSync('dune', ['build', '@melange'], { cwd: root, stdio: 'inherit' });
const modules = resolve(root, '_build/default/ocaml/js/generated/node_modules');

const melange = {
  name: 'melange',
  setup(b) {
    b.onResolve({ filter: /^(celestine|melange)(\.[\w.]+)?\// }, (a) => ({
      path: resolve(modules, a.path),
    }));
  },
};

const dist = resolve(here, 'dist');
await rm(dist, { recursive: true, force: true });
for (const [name, file] of Object.entries(entries)) {
  const path = resolve(here, file);
  for (const [format, ext] of [
    ['esm', 'js'],
    ['cjs', 'cjs'],
  ]) {
    await build({
      entryPoints: [path],
      outfile: resolve(dist, `${name}.${ext}`),
      bundle: true,
      platform: 'neutral',
      target: 'es2020',
      format,
      plugins: [melange],
      logLevel: 'warning',
    });
  }
  const types = path.replace(/\.mjs$/, '.d.ts');
  try {
    await copyFile(types, resolve(dist, `${name}.d.ts`));
    await copyFile(types, resolve(dist, `${name}.d.cts`));
  } catch {}
}
