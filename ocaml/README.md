# Celestine engine (OCaml → Melange JS)

Plan and status: [../REWRITE.md](../REWRITE.md). Rules: [../AGENTS.md](../AGENTS.md#the-rewrite-branch-ocaml-rewrite--read-this-first).

- `lib/` — one module per `formal/Spec/<Module>.lean`; every function cites its Lean name.
- `test/` — native tests over the full reference sets (never shipped).
- `js/` — thin Melange bindings (`*_js.ml`), `entries.mjs`, `build.mjs`, `.d.ts`, JS tests.
- `docs/` — one page per module: formulas → Lean names → generated measurements.

```sh
npm run rewrite:check            # the whole gate
npm run rewrite:check -- --no-bench
node scripts/rewrite/bench.mjs   # cold-per-call vs main (needs `npm run build`)
```
