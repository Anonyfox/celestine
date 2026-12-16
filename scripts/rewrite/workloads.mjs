// Cold-per-call workloads: main (celestine@0.9.0, the last TypeScript release) vs the rewrite (ocaml/js/dist/).
// Each workload gets a fresh array of varying inputs; every call computes from scratch.
// Add workloads when a rung ships the matching function. The bench fails if the rewrite's
// median per call is not below main's.
//
// Shape: {
//   name,                          // main's perf name where one exists (budgets.json perf)
//   inputs(rand) -> any[],         // 1024 varying inputs from a seeded rand() in [0,1)
//   main(mainModule) -> (x) => r,  // mainModule = celestine@0.9.0 (node_modules/celestine-main/dist/index.js); for internal
//                                  // helpers main does not export, main's code inlined verbatim
//                                  // with its source location
//   rewrite(dist) -> (x) => r,     // dist = { [entry]: module } from ocaml/js/dist
// }
// Every scripts/rewrite/workloads/<module>.mjs exports `workloads` and `sizes`; this aggregates them.
import { readdirSync } from 'node:fs';
import { resolve } from 'node:path';

const dir = resolve(import.meta.dirname, 'workloads');
const files = readdirSync(dir)
  .filter((f) => f.endsWith('.mjs') && !f.startsWith('_'))
  .sort();
const modules = await Promise.all(files.map((f) => import(resolve(dir, f))));
export const workloads = modules.flatMap((m) => m.workloads ?? []);
export const sizes = modules.flatMap((m) => m.sizes ?? []);
