// Cold-per-call workloads: main's TypeScript build (dist/) vs the rewrite (ocaml/js/dist/).
// Each workload gets a fresh array of varying inputs; every call computes from scratch.
// Add workloads when a rung ships the matching function. The bench fails if the rewrite's
// median per call is not below main's.
//
// Shape: {
//   name,                          // main's perf name where one exists (budgets.json perf)
//   inputs(rand) -> any[],         // 1024 varying inputs from a seeded rand() in [0,1)
//   main(mainModule) -> (x) => r,  // mainModule = await import('dist/index.js')
//   rewrite(dist) -> (x) => r,     // dist = { [entry]: module } from ocaml/js/dist
// }
export const workloads = [];
