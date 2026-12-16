// Helpers shared by the per-module workload files.
export const many = (rand, f) => Array.from({ length: 1024 }, () => f(rand));
export const pairs = (names, mainPath, entry) => ({
  main: `export { ${names} } from './node_modules/celestine-main/dist/${mainPath}';`,
  rewrite: `export { ${names} } from './ocaml/js/dist/${entry}.js';`,
});
