# Contributing

Toolchain: Node ≥ 20 (`.nvmrc` selects the recommended version); OCaml ≥ 5.3 with dune ≥ 3.23
and Melange ≥ 6 from opam (`opam install . --deps-only --with-test`); Lean v4.24.0 through
elan for the spec (`formal/lean-toolchain`). Install the Node tools with `npm ci`.

Before submitting, run the complete regression check:

```sh
npm run check
```

During work, `npm run build && npm test` (package and JS tests), `npm run test:engine`
(native engine tests), `npm run check:spec` (Lean) and `npm run rewrite:check` (the module
gate with the speed comparison against 0.9.0) are faster.

Read [AGENTS.md](AGENTS.md) for how the engine is built (Lean spec, OCaml engine, Melange
JS) and for the regression contract: precision against JPL Horizons fixtures, size,
performance, API snapshots, and ratchet checks. Budgets may only tighten without explicit
maintainer authorization. Do not hand-edit reference fixtures, generated data or loosen
tolerances to make a check pass.

For precision reports, include the input, actual and expected values, reference
source and settings, coordinate frame, and time scale. Include a minimal program
that reproduces the discrepancy.

Add tests for new behavior and a Keep a Changelog entry under `[Unreleased]` in
CHANGELOG.md for user-visible changes. Keep pull requests focused.
