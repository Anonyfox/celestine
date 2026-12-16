// The rewrite gate: `npm run rewrite:check`. See REWRITE.md "Definition of done".
// Steps: Lean spec builds on Spec/Reals.lean alone (no Mathlib), with no sorry/axiom/admit, and
// every cited Spec name exists; engine lint (see AGENTS.md stages); native build + exams
// (`dune test`: the fast tier; `--exam` adds `dune build @exam`, the full-density certificates and
// the oracle's model error); JS build + tests; size table; cold-per-call bench vs main (rewrite
// must be faster; `--no-bench` skips it).
import { execFileSync, spawnSync } from 'node:child_process';
import { existsSync, readdirSync, readFileSync, statSync } from 'node:fs';
import { homedir } from 'node:os';
import { join, relative, resolve } from 'node:path';
import { build } from 'esbuild';
import { gzipSync } from 'fflate';
import { entries } from '../../ocaml/js/entries.mjs';
import { sizes } from './workloads.mjs';

const root = resolve(import.meta.dirname, '../..');
const skipBench = process.argv.includes('--no-bench');
const fullExam = process.argv.includes('--exam');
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
  // the spec stands on Spec/Reals.lean (core Lean only): no Mathlib, no native_decide
  for (const bad of [
    /\bsorry\b/,
    /^\s*axiom\b/m,
    /\badmit\b/,
    /^\s*import\s+Mathlib/m,
    /\bnative_decide\b/,
  ]) {
    if (bad.test(src)) problems.push(`${relative(root, f)}: contains ${bad.source}`);
  }
}

// Citations: every `Spec.<Ns>.<name>` cited by the engine, the tests, the JS or the docs names a
// declaration under the Lean namespace Spec.<Ns> (matched by its last segment; `name_*` and
// `name_{a,b}` cite a family by prefix).
const declared = new Map(); // 'Spec.X' -> short names declared anywhere under it
for (const f of files(resolve(root, 'formal/Spec'), '.lean')) {
  const stack = [];
  const src = readFileSync(f, 'utf8')
    .replace(/\/-[\s\S]*?-\//g, '')
    .replace(/--.*$/gm, '');
  for (const line of src.split('\n')) {
    const ns = line.match(/^\s*namespace\s+([\w.]+)/);
    if (ns) {
      stack.push(...ns[1].split('.').map((p) => [p, ns[1]]));
      continue;
    }
    const end = line.match(/^\s*end\s+([\w.]+)/);
    if (end) {
      const k = end[1].split('.').length;
      stack.splice(stack.length - k, k);
      continue;
    }
    const d = line.match(
      /^\s*(?:@\[[^\]]*\]\s*)?(?:private\s+|protected\s+|noncomputable\s+)*(?:theorem|lemma|def|abbrev|structure|class|instance|inductive)\s+([\w'.]+)/,
    );
    const path = stack.map(([p]) => p);
    if (path[0] !== 'Spec' || path.length < 2) continue;
    const top = `Spec.${path[1]}`;
    if (!declared.has(top)) declared.set(top, new Set());
    const set = declared.get(top);
    for (const p of path.slice(2)) set.add(p);
    if (d) for (const p of d[1].split('.')) set.add(p);
  }
}
const citing = [
  ...files(resolve(root, 'ocaml'), '.ml'),
  ...files(resolve(root, 'ocaml'), '.mjs'),
  ...files(resolve(root, 'ocaml'), '.md'),
  ...files(resolve(root, 'formal/Spec'), '.lean'),
  resolve(root, 'REWRITE.md'),
  resolve(root, 'AGENTS.md'),
].filter((f) => !/\/(_build|node_modules|dist|\.lake)\//.test(f));
for (const f of citing) {
  const text = readFileSync(f, 'utf8');
  for (const m of text.matchAll(/\bSpec\.([A-Z]\w*)((?:\.[\w']+)*)([_*{]?)/g)) {
    const last0 = m[2].split('.').filter(Boolean).pop();
    // a bare module citation (`Spec.Reals`) names the file formal/Spec/<Module>.lean
    if (!last0 && existsSync(resolve(root, `formal/Spec/${m[1]}.lean`))) continue;
    const names = declared.get(`Spec.${m[1]}`);
    const cite = `Spec.${m[1]}${m[2]}`;
    if (!names) {
      problems.push(`${relative(root, f)}: cites ${cite}: no Lean namespace Spec.${m[1]}`);
      continue;
    }
    const last = m[2].split('.').filter(Boolean).pop();
    if (!last) continue;
    const family = m[3] !== '' || last.endsWith('_');
    const ok = names.has(last) || (family && [...names].some((n) => n.startsWith(last)));
    if (!ok) problems.push(`${relative(root, f)}: cites ${cite}, not declared under Spec.${m[1]}`);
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
  // generated data (committed; `dune build @regen` re-derives and diffs it)
  if (raw.startsWith('(* Generated by ')) continue;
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
if (process.argv.includes('--static-only')) {
  console.log('rewrite:check static checks OK');
  process.exit(0);
}

step('Lean spec (lake build)', 'lake', ['build'], resolve(root, 'formal'));
step('OCaml native build + exams', 'dune', ['build', '@default', '@runtest']);
if (fullExam) step('OCaml full exams (@exam)', 'dune', ['build', '@exam']);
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
