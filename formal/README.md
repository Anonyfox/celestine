# Celestine formal specification

One Lean file per engine module in `Spec/`, imported by `Spec.lean`. Each file defines the
formulas the engine ships (units, domain, boundaries), proves the cheap runtime form equal to
the textbook form, and proves every approximation's error bound. Plan: [../REWRITE.md](../REWRITE.md).

```sh
lake exe cache get   # once, and whenever Mathlib's build is missing: downloads it prebuilt
lake build           # from this directory; uses ~/.elan (Lean v4.24.0, mathlib v4.24.0)
```

Never let `lake build` compile Mathlib itself (about an hour on every core): `rewrite:check` stops
with the command above when the prebuilt Mathlib is missing.

The previous proof tree (N-body model, table certificates) is in git history only (tag
`rewrite-snapshot-2026-12-12`, `attic/formal/`); what was useful is lifted and cited by file.
