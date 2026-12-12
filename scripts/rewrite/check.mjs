// The rewrite gate: `npm run rewrite:check`. See REWRITE.md "Definition of done".
// Steps: Lean spec builds with no sorry/axiom/admit; engine lint (see AGENTS.md stages); native build + tests;
// JS build + tests; size table; cold-per-call bench vs main (rewrite must be faster).
import { execFileSync, spawnSync } from 'node:child_process';
import { readdirSync, readFileSync, statSync } from 'node:fs';
import { homedir } from 'node:os';
import { join, relative, resolve } from 'node:path';
import { build } from 'esbuild';
import { gzipSync } from 'fflate';
import { entries } from '../../ocaml/js/entries.mjs';
import { sizes } from './workloads.mjs';

const root = resolve(import.meta.dirname, '../..');
const skipBench = process.argv.includes('--no-bench');
const problems = [];
const env = { ...process.env, PATH: `${homedir()}/.elan/bin:${process.env.PATH}` };

function step(title, cmd, args, cwd = root) {
  process.stdout.write(`\n== ${title}\n`);
  const r = spawnSync(cmd, args, { cwd, stdio: 'inherit', env });
  if (r.status !== 0) {
    console.error(`\nrewrite:check FAILED at: ${title}`);
    process.exit(1);
  }
}

function files(dir, ext) {
  const out = [];
  for (const name of readdirSync(dir)) {
    const p = join(dir, name);
    if (statSync(p).isDirectory()) out.push(...files(p, ext));
    else if (p.endsWith(ext)) out.push(p);
  }
  return out;
}

// 1. Spec hygiene + build.
for (const f of files(resolve(root, 'formal/Spec'), '.lean').concat(
  resolve(root, 'formal/Spec.lean'),
)) {
  const src = readFileSync(f, 'utf8')
    .replace(/\/-[\s\S]*?-\//g, '')
    .replace(/--.*$/gm, '');
  for (const bad of [/\bsorry\b/, /^\s*axiom\b/m, /\badmit\b/]) {
    if (bad.test(src)) problems.push(`${relative(root, f)}: contains ${bad.source}`);
  }
}

// 2. Engine lint: inputs cite sources, engine cites the spec, no test data, no cross-call state,
// and numbers live in inputs/ (irreducible, sourced) or come from generators, not in engine code.
// Coefficient tables are made of long literals; definitional constants (365, 4, 0.5) are not.
const MAX_ENGINE_LITERALS = 24;
for (const f of files(resolve(root, 'ocaml/lib'), '.ml')) {
  const rel = relative(root, f);
  const raw = readFileSync(f, 'utf8');
  const code = raw.replace(/\(\*[\s\S]*?\*\)/g, '');
  const isInput = rel.startsWith('ocaml/lib/inputs/');
  if (isInput && !/\(\* Source: .+/.test(raw))
    problems.push(`${rel}: input without "(* Source: ... *)"`);
  if (!isInput && !/Spec\.[A-Z]\w*/.test(raw)) problems.push(`${rel}: no Spec.<Name> citation`);
  if (/__fixtures__|ocaml\/test|fixtures/.test(code)) problems.push(`${rel}: references test data`);
  if (/\bHashtbl\b|\blazy\b|\bLazy\.|\bAtomic\b|\bWeak\b|\bEphemeron\b/.test(code)) {
    problems.push(`${rel}: cache/lazy/atomic state is forbidden in the engine`);
  }
  if (/^let\s+\w+\s*(:\s*[^=]+)?=\s*ref\b/m.test(code))
    problems.push(`${rel}: top-level mutable ref`);
  const literals = (code.match(/(?<![\w.])-?\d+\.\d*(?:e[+-]?\d+)?/gi) ?? []).filter(
    (l) =>
      l
        .replace(/^-?0*\.?0*/, '')
        .replace(/e.*$/i, '')
        .replace(/[.-]/g, '')
        .replace(/0+$/, '').length >= 5,
  ).length;
  if (!isInput && literals > MAX_ENGINE_LITERALS) {
    problems.push(
      `${rel}: ${literals} long float literals (≥5 significant digits); numbers belong in inputs/ or a generator`,
    );
  }
}

if (problems.length) {
  console.error(`rewrite:check FAILED (static):\n  ${problems.join('\n  ')}`);
  process.exit(1);
}

step('Lean spec (lake build)', 'lake', ['build'], resolve(root, 'formal'));
step('OCaml native build + tests', 'dune', ['build', '@all', '@runtest']);
step('JS build', 'node', ['ocaml/js/build.mjs']);
const jsTests = files(resolve(root, 'ocaml/js/test'), '.test.mjs');
step('JS tests', 'node', ['--test', ...jsTests]);

// 3. Size: minified + gzip-9 (fflate, mtime 0). Reported against main, not gated: some growth
// is accepted; packaging tricks to shrink numbers are not (AGENTS.md).
const bundle = async (contents) => {
  const out = await build({
    stdin: { contents, resolveDir: root },
    bundle: true,
    minify: true,
    format: 'esm',
    platform: 'neutral',
    write: false,
  });
  const bytes = out.outputFiles[0].contents;
  return { min: bytes.length, gzip: gzipSync(bytes, { level: 9, mtime: 0 }).length };
};
process.stdout.write('\n== Size: whole entries\n| Entry | min | gzip-9 |\n|---|---:|---:|\n');
for (const name of Object.keys(entries)) {
  const s = await bundle(`export * from ${JSON.stringify(`./ocaml/js/dist/${name}.js`)};`);
  console.log(`| ${name} | ${s.min} | ${s.gzip} |`);
}
try {
  statSync(resolve(root, 'dist/index.js'));
} catch {
  execFileSync('npm', ['run', 'build'], { cwd: root, stdio: 'inherit' });
}
process.stdout.write(
  '\n== Size vs main (named imports)\n| Import | main min / gzip | rewrite min / gzip | gzip ratio |\n|---|---:|---:|---:|\n',
);
for (const w of sizes) {
  const m = await bundle(w.main);
  const r = await bundle(w.rewrite);
  console.log(
    `| ${w.name} | ${m.min} / ${m.gzip} | ${r.min} / ${r.gzip} | ${(r.gzip / m.gzip).toFixed(3)} |`,
  );
}

// 4. Speed vs main.
if (!skipBench) {
  // Timing is noisy on a busy machine: one retry, then fail (same policy as main's perf gate).
  const run = () =>
    spawnSync('node', ['scripts/rewrite/bench.mjs'], { cwd: root, stdio: 'inherit', env });
  process.stdout.write('\n== Cold-per-call bench vs main (rewrite must be faster)\n');
  if (run().status !== 0) {
    process.stdout.write('\nretrying the bench once\n');
    if (run().status !== 0) {
      console.error('\nrewrite:check FAILED at: bench vs main');
      process.exit(1);
    }
  }
}
console.log('\nrewrite:check OK');
