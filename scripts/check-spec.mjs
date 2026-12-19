// `npm run check:spec`: the Lean spec builds on Spec/Reals.lean alone (core Lean, no Mathlib), with
// no sorry, axiom, admit or native_decide, and every `Spec.*` name cited by the engine, the JS,
// the tests or the docs exists.
import { spawnSync } from 'node:child_process';
import { existsSync, readdirSync, readFileSync, statSync } from 'node:fs';
import { homedir } from 'node:os';
import { join, relative, resolve } from 'node:path';

const root = resolve(import.meta.dirname, '..');
const problems = [];

function files(dir, ext) {
  const out = [];
  for (const name of readdirSync(dir)) {
    const p = join(dir, name);
    if (statSync(p).isDirectory()) out.push(...files(p, ext));
    else if (p.endsWith(ext)) out.push(p);
  }
  return out;
}
const code = (f) =>
  readFileSync(f, 'utf8')
    .replace(/\/-[\s\S]*?-\//g, '')
    .replace(/--.*$/gm, '');

const lean = files(resolve(root, 'formal/Spec'), '.lean');
for (const f of [...lean, resolve(root, 'formal/Spec.lean')]) {
  const src = code(f);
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

// Declarations by top namespace Spec.<Module> (matched by last segment; `name_*` and
// `name_{a,b}` cite a family by prefix).
const declared = new Map();
for (const f of lean) {
  const stack = [];
  for (const line of code(f).split('\n')) {
    const ns = line.match(/^\s*namespace\s+([\w.]+)/);
    if (ns) {
      stack.push(...ns[1].split('.'));
      continue;
    }
    const end = line.match(/^\s*end\s+([\w.]+)/);
    if (end) {
      stack.splice(stack.length - end[1].split('.').length);
      continue;
    }
    if (stack[0] !== 'Spec' || stack.length < 2) continue;
    const top = `Spec.${stack[1]}`;
    if (!declared.has(top)) declared.set(top, new Set());
    const set = declared.get(top);
    for (const p of stack.slice(2)) set.add(p);
    const d = line.match(
      /^\s*(?:@\[[^\]]*\]\s*)?(?:private\s+|protected\s+|noncomputable\s+)*(?:theorem|lemma|def|abbrev|structure|class|instance|inductive)\s+([\w'.]+)/,
    );
    if (d) for (const p of d[1].split('.')) set.add(p);
  }
}
const citing = [
  ...files(resolve(root, 'ocaml'), '.ml'),
  ...files(resolve(root, 'ocaml'), '.mjs'),
  ...files(resolve(root, 'ocaml'), '.md'),
  ...lean,
  resolve(root, 'AGENTS.md'),
  resolve(root, 'README.md'),
].filter((f) => !/\/(_build|node_modules|dist|\.lake)\//.test(f));
for (const f of citing) {
  for (const m of readFileSync(f, 'utf8').matchAll(/\bSpec\.([A-Z]\w*)((?:\.[\w']+)*)([_*{]?)/g)) {
    const last = m[2].split('.').filter(Boolean).pop();
    const cite = `Spec.${m[1]}${m[2]}`;
    if (!last && existsSync(resolve(root, `formal/Spec/${m[1]}.lean`))) continue;
    const names = declared.get(`Spec.${m[1]}`);
    if (!names) {
      problems.push(`${relative(root, f)}: cites ${cite}: no Lean namespace Spec.${m[1]}`);
      continue;
    }
    if (!last) continue;
    const family = m[3] !== '' || last.endsWith('_');
    if (!(names.has(last) || (family && [...names].some((n) => n.startsWith(last)))))
      problems.push(`${relative(root, f)}: cites ${cite}, not declared under Spec.${m[1]}`);
  }
}

if (problems.length) {
  console.error(problems.join('\n'));
  process.exit(1);
}
const env = { ...process.env, PATH: `${homedir()}/.elan/bin:${process.env.PATH}` };
const r = spawnSync('lake', ['build'], { cwd: resolve(root, 'formal'), stdio: 'inherit', env });
process.exit(r.status ?? 1);
