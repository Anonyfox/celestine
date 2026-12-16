// Interleaved cold-per-call benchmark: rewrite JS vs main TS on identical varying inputs.
// Usage: node scripts/rewrite/bench.mjs [--json] [filter]
// Exit code 1 when any workload's median ratio (rewrite/main) is >= 1.
import { existsSync } from 'node:fs';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { entries } from '../../ocaml/js/entries.mjs';
import { workloads } from './workloads.mjs';

const root = resolve(import.meta.dirname, '../..');
const args = process.argv.slice(2);
const json = args.includes('--json');
const filter = args.find((a) => !a.startsWith('--'));
const selected = workloads.filter((w) => !filter || w.name.includes(filter));

function rng(seed) {
  let s = seed >>> 0;
  return () => {
    s = (s + 0x6d2b79f5) >>> 0;
    let t = s;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

let sink = 0;

/**
 * A timing loop of its own for each participant, so every call site stays monomorphic as in a
 * real consumer (a shared loop would measure megamorphic dispatch instead of the function).
 * Returns ns per call over one pass of all inputs, repeated until >= 20 ms.
 */
function timer() {
  const loop = new Function(
    'fn',
    'inputs',
    'reps',
    `let acc = 0;
     for (let k = 0; k < reps; k++)
       for (let i = 0; i < inputs.length; i++) {
         const r = fn(inputs[i]);
         acc += typeof r === 'number' ? r : r === undefined ? 0 : 1;
       }
     return acc;`,
  );
  return (fn, inputs) => {
    let reps = 1;
    for (;;) {
      const t0 = process.hrtime.bigint();
      sink += loop(fn, inputs, reps);
      const ns = Number(process.hrtime.bigint() - t0);
      if (ns >= 20e6) return ns / (reps * inputs.length);
      reps *= 2;
    }
  };
}

const median = (xs) => {
  const s = [...xs].sort((a, b) => a - b);
  const m = s.length >> 1;
  return s.length % 2 ? s[m] : (s[m - 1] + s[m]) / 2;
};

if (selected.length === 0) {
  if (!json) console.log('bench: no workloads registered yet');
  else console.log('[]');
  process.exit(0);
}
// main: the last TypeScript release, celestine@0.9.0 (devDependency `celestine-main`)
const mainDist = resolve(root, 'node_modules/celestine-main/dist');
const main = { ...(await import(pathToFileURL(resolve(mainDist, 'index.js')).href)) };
// subpaths main does not re-export from its root (e.g. events)
for (const sub of ['events', 'retrograde']) {
  const f = resolve(mainDist, sub, 'index.js');
  if (!main[sub] && existsSync(f)) main[sub] = await import(pathToFileURL(f).href);
}
const dist = {};
for (const name of Object.keys(entries)) {
  dist[name] = await import(pathToFileURL(resolve(root, 'ocaml/js/dist', `${name}.js`)).href);
}

const rounds = 15;
const results = [];
let failed = false;
for (const w of selected) {
  const inputs = w.inputs(rng(0x5eed));
  const a = w.main(main);
  const b = w.rewrite(dist);
  const timeA = timer();
  const timeB = timer();
  const time = (fn, xs) => (fn === a ? timeA : timeB)(fn, xs);
  time(a, inputs);
  time(b, inputs); // JIT warm-up only; inputs differ per call so no result reuse helps
  const ta = [];
  const tb = [];
  const ratios = [];
  for (let r = 0; r < rounds; r++) {
    const [x, y] = r % 2 ? [time(b, inputs), time(a, inputs)] : [null, null];
    const ma = r % 2 ? y : time(a, inputs);
    const mb = r % 2 ? x : time(b, inputs);
    ta.push(ma);
    tb.push(mb);
    ratios.push(mb / ma);
  }
  const row = { name: w.name, mainNs: median(ta), rewriteNs: median(tb), ratio: median(ratios) };
  if (row.ratio >= 1) failed = true;
  results.push(row);
}

if (json) console.log(JSON.stringify(results));
else {
  console.log('| Workload | main ns/call | rewrite ns/call | ratio |\n|---|---:|---:|---:|');
  for (const r of results) {
    console.log(
      `| ${r.name} | ${r.mainNs.toFixed(1)} | ${r.rewriteNs.toFixed(1)} | ${r.ratio.toFixed(3)} |`,
    );
  }
}
if (sink === 42) console.log(''); // keep results observable
process.exit(failed ? 1 : 0);
