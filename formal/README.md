# Celestine formal specification

One Lean file per engine module in `Spec/`. Each file defines the formulas the engine ships
(units, domain, boundaries), proves the cheap runtime form equal to the textbook form, and proves
every approximation's error bound. Plan: [../REWRITE.md](../REWRITE.md).

Everything stands on [`Spec/Reals.lean`](Spec/Reals.lean): the class `Reals R` lists the facts of
real analysis the spec uses (ordered field, floor, square root, π, sin/cos with their Taylor
bounds, the inverse functions, exp, derivatives, the mean value and intermediate value theorems).
Every theorem is proved for any `R` with those laws, the real numbers included, in plain Lean 4:
no Mathlib, no dependencies.

```sh
lake build           # from this directory; ~/.elan, Lean v4.24.0; seconds from clean
```

The previous proof tree (N-body model, table certificates) is in git history only (tag
`rewrite-snapshot-2026-12-12`, `attic/formal/`); what was useful is lifted and cited by file.
