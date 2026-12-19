# Contributing

Toolchain: Node ≥ 20 (`.nvmrc` selects the recommended version); OCaml ≥ 5.3 with dune ≥ 3.23
and Melange ≥ 6 from opam (`opam install . --deps-only --with-test`); Lean v4.24.0 through
elan for the spec (`formal/lean-toolchain`, no dependencies, seconds to build). Install the Node
tools with `npm ci`.

Before submitting, run the whole check (Lean spec, types, lint, native engine tests, package
build, JS tests):

```sh
npm run check
```

During work, `npm run test:engine` (native engine tests), `npm run build && npm test` (package
and JS tests) and `npm run check:spec` (Lean) are faster. `npm run test:exam` runs the
full-density exams.

Read [AGENTS.md](AGENTS.md) for how the engine is built: Lean spec, then the OCaml engine
derived from first principles, then the Melange JS. Generated data (`ocaml/lib/*_data.ml`) is
never edited by hand; change a generator or its inputs and run `npm run regen -- --write`.
Reference fixtures under `ocaml/test/fixtures/` come only from the committed fetch scripts.

For precision reports, include the input, actual and expected values, reference
source and settings, coordinate frame, and time scale. Include a minimal program
that reproduces the discrepancy.

Add tests for new behavior and a Keep a Changelog entry under `[Unreleased]` in
CHANGELOG.md for user-visible changes. Keep pull requests focused.
