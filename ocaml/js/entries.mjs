// Public subpath entries: subpath name -> hand-written binding in ocaml/js/src (+ .d.ts beside it).
// `numerics` is internal (tests/bench) and is dropped at packaging (REWRITE.md module 13).
export const entries = {
  numerics: 'src/numerics.mjs',
  time: 'src/time.mjs',
};
