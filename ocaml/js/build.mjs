// Builds JavaScript from the Melange output.
//
// `node build.mjs`: ocaml/js/dist/<entry>.{js,cjs,d.ts,d.cts}, one self-contained bundle per
// module (tests, bench, gate).
//
// `node build.mjs --package <dir>`: the published package under <dir>/dist, one entry (the root):
// - dist/index.js: an ES module graph (Rollup, one file per module; the package declares no side
//   effects), so a consumer's bundler keeps only the modules behind the names it imports;
// - dist/index.cjs: one CommonJS bundle;
// - dist/<module>.d.ts / .d.cts: the declarations, re-exported by dist/index.d.ts / .d.cts.
import { execFileSync } from 'node:child_process';
import { mkdir, readFile, rm, writeFile } from 'node:fs/promises';
import { dirname, relative, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { build } from 'esbuild';
import { rollup } from 'rollup';
import { entries, internal } from './entries.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const root = resolve(here, '../..');
const pkg = process.argv.indexOf('--package');
const out = pkg < 0 ? null : resolve(process.argv[pkg + 1] ?? '.');
// CELESTINE_PREBUILT: the Melange output is already in _build (e.g. a CI artifact); no toolchain
if (!process.env.CELESTINE_PREBUILT)
  execFileSync('dune', ['build', '@melange'], { cwd: root, stdio: 'inherit' });
const modules = resolve(root, '_build/default/ocaml/js/generated/node_modules');
const pattern = /^(celestine-js|melange)(\.[\w.]+)?\//;
// a declaration file for CommonJS consumers: relative imports point at the .d.cts siblings
const cts = (text) => text.replace(/from '(\.\/[\w/]+)\.js'/g, "from '$1.cjs'");
// the declarations every module's types share
const shared = async (dist) => {
  const text = await readFile(resolve(here, 'src/shared/types.d.ts'), 'utf8');
  await mkdir(resolve(dist, 'shared'), { recursive: true });
  await writeFile(resolve(dist, 'shared/types.d.ts'), text);
  await writeFile(resolve(dist, 'shared/types.d.cts'), text);
};

if (!out) {
  const melange = {
    name: 'melange',
    setup(b) {
      b.onResolve({ filter: pattern }, (a) => ({ path: resolve(modules, a.path) }));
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
    let text;
    try {
      text = await readFile(path.replace(/\.mjs$/, '.d.ts'), 'utf8');
    } catch {
      continue;
    }
    await writeFile(resolve(dist, `${name}.d.ts`), text);
    await writeFile(resolve(dist, `${name}.d.cts`), cts(text));
  }
  await shared(dist);
} else {
  const dist = resolve(out, 'dist');
  await rm(dist, { recursive: true, force: true });
  const entry = resolve(here, 'src/index.mjs');
  // ESM: one file per module; the Melange runtime and engine under lib/
  const bundle = await rollup({
    input: entry,
    plugins: [
      { name: 'melange', resolveId: (id) => (pattern.test(id) ? resolve(modules, id) : null) },
    ],
    treeshake: { moduleSideEffects: false },
    onwarn: (w, warn) => (w.code === 'CIRCULAR_DEPENDENCY' ? undefined : warn(w)),
  });
  await bundle.write({
    dir: dist,
    format: 'es',
    preserveModules: true,
    preserveModulesRoot: here,
    entryFileNames: (chunk) => {
      const id = relative(here, chunk.facadeModuleId ?? chunk.name);
      const m = /node_modules\/(.*)\.js$/.exec(relative(root, chunk.facadeModuleId ?? ''));
      return m
        ? `lib/${m[1].replace(/^celestine-js/, 'celestine')}.js`
        : `${id.replace(/^src\//, '').replace(/\.mjs$/, '')}.js`;
    },
  });
  await bundle.close();
  // CJS: one bundle
  await build({
    entryPoints: [entry],
    outfile: resolve(dist, 'index.cjs'),
    bundle: true,
    platform: 'neutral',
    target: 'es2020',
    format: 'cjs',
    plugins: [
      {
        name: 'melange',
        setup: (b) => b.onResolve({ filter: pattern }, (a) => ({ path: resolve(modules, a.path) })),
      },
    ],
    logLevel: 'warning',
  });
  // declarations: every public module's, plus the root's
  for (const name of Object.keys(entries)) {
    if (internal.includes(name)) continue;
    let text;
    try {
      text = await readFile(resolve(here, `src/${name}.d.ts`), 'utf8');
    } catch {
      continue;
    }
    await mkdir(dist, { recursive: true });
    await writeFile(resolve(dist, `${name}.d.ts`), text);
    await writeFile(resolve(dist, `${name}.d.cts`), cts(text));
  }
  await shared(dist);
}
