// Re-derives the committed generated data from ocaml/gen/inputs and compares it byte for byte:
//   ocaml/lib/delta_t_record.ml  (module 2, ocaml/gen/delta_t_gen.ml, seconds)
//   ocaml/lib/frames_data.ml     (module 4, ocaml/gen/frames_gen.ml, ≈ 2 min)
//   ocaml/lib/ephemeris_data.ml  (modules 5–7, ocaml/gen/ephemeris_gen.ml, ≈ 15–25 min; progress
//                                 per body on stderr)
// Usage: node scripts/rewrite/regen.mjs [--write] [delta_t|frames|ephemeris ...]
// Without --write it fails when any file differs; with --write it replaces the committed files.
// No build runs a generator: the data is committed and dune compiles it as it is.
import { execFileSync, spawnSync } from 'node:child_process';
import { readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';

const root = resolve(import.meta.dirname, '../..');
const write = process.argv.includes('--write');
const only = process.argv.slice(2).filter((a) => !a.startsWith('--'));
const inputs = resolve(root, 'ocaml/gen/inputs');
const jobs = [
  [
    'delta_t',
    'delta_t_gen.exe',
    'delta_t_record.ml',
    [resolve(inputs, 'usno_delta_t.tsv'), resolve(inputs, 'smh2016_table_s15.txt')],
  ],
  ['frames', 'frames_gen.exe', 'frames_data.ml', [resolve(inputs, 'epoch_states.tsv'), '1000']],
  [
    'ephemeris',
    'ephemeris_gen.exe',
    'ephemeris_data.ml',
    [resolve(inputs, 'epoch_states.tsv'), '1000'],
  ],
].filter(([name]) => only.length === 0 || only.includes(name));

execFileSync('dune', ['build', ...jobs.map(([, exe]) => `./ocaml/gen/${exe}`)], {
  cwd: root,
  stdio: 'inherit',
});
let differ = 0;
for (const [name, exe, file, args] of jobs) {
  const started = Date.now();
  console.error(`regen: ${name} …`);
  const r = spawnSync(resolve(root, '_build/default/ocaml/gen', exe), args, {
    cwd: root,
    maxBuffer: 1 << 28,
    stdio: ['ignore', 'pipe', 'inherit'],
  });
  if (r.status !== 0) throw new Error(`${exe} failed`);
  const path = resolve(root, 'ocaml/lib', file);
  const same = Buffer.compare(r.stdout, readFileSync(path)) === 0;
  console.log(
    `regen: ${file} ${same ? 'identical' : write ? 'updated' : 'DIFFERS'} (${Math.round((Date.now() - started) / 1000)} s)`,
  );
  if (!same && write) writeFileSync(path, r.stdout);
  if (!same && !write) differ++;
}
process.exit(differ ? 1 : 0);
