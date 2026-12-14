// Builds ocaml/js/dist from the Melange output: one self-contained bundle per public subpath,
// dist/<entry>.js (ESM) and dist/<entry>.cjs, plus the hand-written <entry>.d.ts / .d.cts.
// No internal module graph, no chunks: a consumer imports `celestine/<entry>` and nothing else.
import { execFileSync } from 'node:child_process';
import { mkdir, readFile, rm, writeFile } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { build } from 'esbuild';
import { entries, internal } from './entries.mjs';

// `node build.mjs`: ocaml/js/dist/<entry>.{js,cjs,d.ts,d.cts} (tests, bench, gate).
// `node build.mjs --package <dir>`: the published layout under <dir>/dist: the root at
// dist/index.*, every public subpath at dist/<entry>/index.*, internal entries left out.
const pkg = process.argv.indexOf('--package');
const out = pkg < 0 ? null : resolve(process.argv[pkg + 1] ?? '.');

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

const dist = out ? resolve(out, 'dist') : resolve(here, 'dist');
await rm(dist, { recursive: true, force: true });
const target = (name, ext) => (out ? (name === 'index' ? `index.${ext}` : `${name}/index.${ext}`) : `${name}.${ext}`);
for (const [name, file] of Object.entries(entries)) {
  if (out && internal.includes(name)) continue;
  const path = resolve(here, file);
  for (const [format, ext] of [
    ['esm', 'js'],
    ['cjs', 'cjs'],
  ]) {
    await build({
      entryPoints: [path],
      outfile: resolve(dist, target(name, ext)),
      bundle: true,
      platform: 'neutral',
      target: 'es2020',
      format,
      plugins: [melange],
      logLevel: 'warning',
    });
  }
  const types = path.replace(/\.mjs$/, '.d.ts');
  let text;
  try {
    text = await readFile(types, 'utf8');
  } catch {
    continue;
  }
  // the root's type re-exports point at the subpaths' declarations
  const to = (ext) => (out && name === 'index' ? text.replace(/from '\.\/([a-z]+)\.js'/g, `from './$1/index.${ext}'`) : text);
  await mkdir(dirname(resolve(dist, target(name, 'd.ts'))), { recursive: true });
  await writeFile(resolve(dist, target(name, 'd.ts')), to('js'));
  await writeFile(resolve(dist, target(name, 'd.cts')), to('cjs'));
}
