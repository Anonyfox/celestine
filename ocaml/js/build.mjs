import { execFileSync } from 'node:child_process';
import { copyFile, rm, writeFile } from 'node:fs/promises';
import { resolve } from 'node:path';
import { rollup } from 'rollup';

execFileSync('dune', ['build', '--root', '.', '@melange'], { cwd: '../..', stdio: 'inherit' });
const generated = resolve('../../_build/default/ocaml/js/generated');
const modules = ['ephemeris', 'events', 'chart', 'aspects', 'houses', 'zodiac', 'progressions', 'time'];
const input = Object.fromEntries(modules.map((name) => [name, resolve(name + '.mjs')]));
input.index = resolve('root.mjs');
const options = {
  treeshake: { moduleSideEffects: false },
  plugins: [{
    name: 'melange-modules',
    resolveId(id, importer) {
      if (importer === input.index && id.startsWith('celestine/')) {
        return input[id.slice('celestine/'.length)];
      }
      if (id === 'horizon-bindings') return resolve(generated, 'ocaml/js/horizon_bindings.js');
      if (id === 'melange-entry') return resolve(generated, 'ocaml/js/index.js');
      if (id === 'zoneinfo-kernel') {
        return resolve(generated, 'node_modules/celestine.zoneinfo/celestine_zoneinfo.js');
      }
      if (/^(celestine|melange|melange\.js)\//.test(id)) return resolve(generated, 'node_modules', id);
    },
  }],
};
let groups;
function manualChunks(id, { getModuleInfo }) {
  if (!groups) {
    // Use reachability so a new model automatically travels with the catalog.
    // Keep lightweight public imports independent of the coefficient tables.
    function dependencies(names) {
      const seen = new Set();
      function visit(id) {
        if (seen.has(id)) return;
        seen.add(id);
        for (const child of getModuleInfo(id).importedIds) visit(child);
      }
      for (const name of names) visit(input[name]);
      return seen;
    }
    const foundations = dependencies(['time', 'zodiac', 'houses', 'aspects']);
    groups = new Map();
    for (const file of dependencies(['ephemeris'])) {
      // Isolating runtime initialization preserves named consumer tree shaking.
      const runtime = file.includes('/node_modules/melange') || file.endsWith('/immutable_table.js');
      groups.set(file, runtime ? 'runtime' : foundations.has(file) ? 'foundation' : 'planets');
    }
  }
  // Only the phase grid uses atomics. Keep its helpers out of the shared Time runtime.
  if (id.endsWith('/melange/atomic.js')) return 'planets';
  if (id.endsWith('/immutable_table.js')) return 'table-lock';
  if (id.endsWith('/melange/float.js')) return 'floats';
  if (id.endsWith('/caml_js_exceptions.js') || id.endsWith('/caml_exceptions.js')) return 'exceptions';
  if (id.endsWith('/celestine_zoneinfo.js')) return 'zoneinfo';
  if (id.endsWith('/delta_t_table.js') || id.endsWith('/time_knots_data.js')) return 'time-knots';
  return groups.get(id);
}

await rm('dist', { recursive: true, force: true });
const esm = await rollup({
  ...options, input,
  external: (id, importer) => importer === input.index && id.startsWith('celestine/'),
});
try {
  await esm.write({
    dir: 'dist', format: 'es', manualChunks, onlyExplicitManualChunks: true,
    hoistTransitiveImports: false, chunkFileNames: 'internal/[hash].js',
  });
} finally {
  await esm.close();
}

// Node's CommonJS loader caches the one kernel shared by every public wrapper.
const cjs = await rollup({ ...options, input: input.index });
try {
  await cjs.write({ file: 'dist/index.cjs', format: 'cjs' });
} finally {
  await cjs.close();
}
for (const name of modules) {
  await writeFile('dist/' + name + '.cjs', "module.exports = require('./index.cjs')." + name + ";\n");
}
for (const declaration of ['ts', 'cts']) {
  await copyFile('root.d.ts', 'dist/index.d.' + declaration);
  for (const name of modules) {
    await copyFile((name === 'time' ? 'index' : name) + '.d.ts', 'dist/' + name + '.d.' + declaration);
  }
}
await copyFile('../../LICENSE', 'dist/LICENSE');
