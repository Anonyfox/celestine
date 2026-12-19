# Numerics (rung 1)

Spec: [formal/Spec/Numerics.lean](../../formal/Spec/Numerics.lean). Engine: [ocaml/lib/numerics.ml](../lib/numerics.ml).

| Runtime function | Lean | What is proven |
|---|---|---|
| `norm_deg` | `normDeg`, `normDeg_of_rem`, `normDeg_unique` | result in [0,360), congruent mod 360; the `rem` + one `+360` runtime form equals it |
| `signed_deg` | `signedDeg`, `signedDeg_range`, `signedDeg_congr` | result in [-180,180), congruent mod 360 |
| `horner` | `horner`, `horner_eq` | equals the power sum |
| `sin_cos_multiples` | `sinCosMul`, `sinCosMul_eq` | rotation recurrence gives sin(kx), cos(kx) exactly over ℝ |

Not proven: binary64 rounding. `norm_deg` handles the single rounding of `r + 360` (can only
reach 360, mapped to 0). Recurrence rounding is measured: max abs error 1.9e-14 for k < 64
over 10,000 angles (native and JS tests).

Why it matters: main calls `Math.sin`/`Math.cos` once per series term (VSOP87 in
`src/ephemeris/planets/precision.ts:11`, lunar terms in `src/ephemeris/moon.ts`). Series whose
arguments are integer combinations of a few fundamental angles need one sin/cos per
fundamental angle; the rest is `sinCosMul` plus angle addition (`sinCos_add`).

Measured during the rewrite against 0.9.0 (arm64 macOS, Node 24, cold-per-call, 2026-12-12):

| Workload | main ns/call | rewrite ns/call | ratio |
|---|---:|---:|---:|
| numerics.normDeg | 13.8 | 10.9 | 0.801 |
| numerics.sinCos16 | 449.6 | 345.0 | 0.771 |

Size (internal entry, whole module): 532 B min / 345 B gzip-9.
