# Celestine engine (OCaml → Melange JS)

How the engine is built and the rules for changing it: [../AGENTS.md](../AGENTS.md).

- `lib/` — the engine, one module per `formal/Spec/<Module>.lean`; every function cites its Lean
  name. `lib/inputs/` holds the irreducible inputs, `lib/*_data.ml` the committed derived data.
- `gen/` — the generators that derive that data from the inputs (`npm run regen`).
- `oracle/` — the slow, faithful N-body and Earth-rotation solver the generators and exams use.
- `test/` — native tests and exams over the full reference sets (never shipped).
- `js/` — thin Melange bindings, `src/*.mjs` and `.d.ts` (the public API), `build.mjs`, JS tests.
- `docs/` — one page per module: formulas → Lean names → measurements.

```sh
npm run test:engine   # native build and tests (dune build @default @runtest)
npm run test:exam     # full-density exams and the oracle's model error
npm run build         # the npm package in dist/
npm test              # JS tests against it
npm run regen         # re-derive the committed generated data, byte for byte (≈ 25 min)
```
