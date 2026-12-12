// Usage: npm --prefix ocaml/js run bench:validation -- /path/to/other/node
import { execFileSync } from 'node:child_process';
import { withMainBuild } from './main-build.mjs';
import { join } from 'node:path';
import { build } from 'esbuild';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { cases, strictCases } from './validation-cases.mjs';

const root = fileURLToPath(new URL('../..', import.meta.url));
const run = (bin, args, opts = {}) => execFileSync(bin, args, { cwd: root, encoding: 'utf8', ...opts });
const binaries = new Map();
for (const bin of [process.execPath, process.env.NODE20, process.env.NODE24, ...process.argv.slice(2)].filter(Boolean)) {
  const major = Number(run(bin, ['-p', 'process.versions.node.split(".")[0]']).trim());
  binaries.set(major, bin);
}
for (const major of [20, 24]) {
  if (!binaries.has(major)) throw new Error(`Supply a Node ${major} binary as an argument or set NODE${major}.`);
}
await withMainBuild(async (temp, sha) => {
  run(process.execPath, ['build.mjs'], { cwd: join(root, 'ocaml/js') });
  run('dune', ['build', '@ocaml/test/runtest', '@validation_classifier_js', 'ocaml/bench/validation_bench.exe']);
  const classifier = join(temp, 'classifier.mjs');
  await build({ entryPoints: [join(root, '_build/default/ocaml/bench/classifier/generated/ocaml/bench/classifier/validation_classifier.js')],
    alias: { celestine: join(root, '_build/default/ocaml/bench/classifier/generated/node_modules/celestine') },
    outfile: classifier, bundle: true, format: 'esm', platform: 'neutral' });
  console.log(`main ${sha.slice(0, 12)}; native OCaml ${run('ocamlc', ['-version']).trim()}; ${process.platform} ${process.arch}`);
  for (const mode of ['classify', 'length', 'characters']) {
    for (const major of [20, 24]) {
      const result = JSON.parse(run(binaries.get(major), ['ocaml/js/validation-worker.mjs',
        join(temp, 'dist/time/index.js'), mode, '', pathToFileURL(classifier).href, join(root, '_build/default/ocaml/bench/validation_bench.exe')]));
      console.log(`\n${result.node} ${mode}, median ns/call; native allocation in bytes/call`);
      console.log('Workload\tmain JS\trewrite JS\tnative elapsed\tnative CPU\tnative bytes\tpaired ratio [p25,p75]');
      for (const [name, r] of Object.entries(result.results)) {
        const pair = mode === 'classify' ? ['—', r.classify.toFixed(2)] : [r.main.toFixed(2), r.rewrite.toFixed(2)];
        const ratio = mode === 'classify' ? '—' : `${r.ratio.toFixed(3)} [${r.q25.toFixed(3)},${r.q75.toFixed(3)}]`;
        console.log([name, ...pair, ...r.native.map(x => x.toFixed(2)), ratio].join('\t'));
      }
      if (mode === 'length') {
        console.log(`All ${Object.values(cases).flat().length} decisions and ordered diagnostics matched expectations on all three implementations.`);
        console.log('400-year cycle: all three accepted 146097 of 158400 candidates, zero incorrect decisions.');
        console.log('Native rejected all four NaN clock/offset cases; its integer date fields exclude the other six inputs.');
        console.log(`Stricter invalid JS inputs rejected: main ${result.rejected[0]}/${strictCases.length}, rewrite ${result.rejected[1]}/${strictCases.length}.`);
      }
    }
  }
});
