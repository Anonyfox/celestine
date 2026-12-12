# Solar-system dynamics (module 3: physics + oracle)

Spec: [formal/Spec/Dynamics.lean](../../formal/Spec/Dynamics.lean). Oracle (test-only, never
shipped): [ocaml/test/oracle/dynamics.ml](../test/oracle/dynamics.ml). Exam:
[ocaml/test/dynamics_test.ml](../test/dynamics_test.ml). No public API: modules 4–7 derive their
fast forms from this model and are measured against this oracle.

## The model (stage P)

| Physics | Lean | Note |
|---|---|---|
| Newton, all pairs, one reciprocal cube per pair | `pull`, `pair_reaction`, `total_force_zero` | barycentre moves uniformly |
| Full 1PN (EIH, Park et al. 2021 eq. 27) from Sun, planets, Earth, Moon, Pluto | `eih`, `eih_schwarzschild` | its single-source limit is the solar Schwarzschild term |
| Earth J₂ on Moon and Sun, with reaction; spin axis turned by the reaction torque | `quad`, `quad_torque`, `axis_rate_orthogonal` | precession and nutation are outputs |
| Moon's locked figure (J₂ + 6 C₂₂) | `Figure.locked` | libration and tilt omitted |
| Tidal braking of the Moon as along-track aₜ = −a ṅ/3 | `kepler_rate`, `gauss_circular`, `tidal_along_track` | same LLR ṅ as module 2's ΔT |

Irreducible inputs: DE440 GM of 27 massive bodies and one barycentric ICRF state per body at
JD 2451545.0 TDB from JPL Horizons (DE441 and JPL small-body solutions):
[`ocaml/gen/inputs/epoch_states.tsv`](../gen/inputs/epoch_states.tsv), fetched by
`scripts/rewrite/fetch-dynamics-inputs.mjs`. Bodies: the Sun; Mercury, Venus, Earth and Moon; the
Mars to Pluto system barycentres; Chiron (massless); and the 16 most massive asteroids. Constants in
[`earth_rotation.ml`](../lib/inputs/earth_rotation.ml): Earth J₂ (IERS 2010), C/MR², spin rate,
radius; lunar J₂, C₂₂, radius (LP150Q); lunar ṅ (LLR).

Each effect was added because the exam showed it was needed:

| Model step | Moon max ″, 1900–2100 | Sun | Mercury |
|---|---:|---:|---:|
| Newton + solar Schwarzschild | 982 | 0.031 | 0.067 |
| + Earth J₂ and spin axis | 212 | 0.010 | 0.024 |
| + full EIH 1PN | 33 | 0.003 | 0.031 |
| + Moon's locked figure | 7.2 | 0.002 | 0.029 |

## Oracle (stage O)

Eighth-order Störmer–Cowell on all positions, with the spin axis by Adams–Bashforth on the same
step. The start uses RK4 at h/8. The step is h = 0.125 day: at 0.5 day the explicit method is
unstable for the Moon (ω·h ≈ 0.115), and the attic never met this because it merged Earth and Moon.
Every exam epoch lies on the step grid, so nothing is interpolated.

- Newtonian energy drift over 100 years: 3.6e-13 (relative).
- Step halving (0.125 → 0.0625 day) moves the Moon by at most 0.44″ per century. This is the
  oracle's own integration error budget, gated at < 1″ per century.

## Model error against JPL Horizons

Geocentric direction error over 5,333 epochs at 137-day spacing, 1000–3000 (the small bodies use
2,400 epochs over 1600–2500, which is the Horizons span):

| Body | geocentric max ″ 1000–3000 | max ″ 1800–2200 | max ″ 1900–2100 | RMS ″ | epochs |
|---|---:|---:|---:|---:|---:|
| Sun | 0.128 | 0.006 | 0.002 | 0.052 | 5333 |
| Moon | 112.873 | 15.018 | 7.215 | 45.313 | 5333 |
| Mercury | 0.362 | 0.054 | 0.029 | 0.100 | 5333 |
| Venus | 0.199 | 0.024 | 0.012 | 0.060 | 5333 |
| Mars-system | 1.375 | 0.276 | 0.057 | 0.163 | 5333 |
| Jupiter-system | 0.144 | 0.025 | 0.012 | 0.057 | 5333 |
| Saturn-system | 0.033 | 0.002 | 0.001 | 0.009 | 5333 |
| Uranus-system | 0.125 | 0.026 | 0.010 | 0.062 | 5333 |
| Neptune-system | 0.568 | 0.072 | 0.043 | 0.249 | 5333 |
| Pluto-system | 0.557 | 0.102 | 0.023 | 0.255 | 5333 |
| Chiron | 0.024 | 0.004 | 0.002 | 0.004 | 2400 |
| Ceres | 0.259 | 0.106 | 0.051 | 0.085 | 2400 |
| Pallas | 0.097 | 0.034 | 0.016 | 0.020 | 2400 |
| Juno | 0.035 | 0.013 | 0.006 | 0.006 | 2400 |
| Vesta | 0.113 | 0.050 | 0.024 | 0.034 | 2400 |

Moon by century (signed along-track error, distance error):

```
  Moon 1000–1100: signed error   -112.87 …    -66.01 ″, |Δr| ≤    17.81 km
  Moon 1100–1200: signed error    -98.64 …    -54.16 ″, |Δr| ≤    16.31 km
  Moon 1200–1300: signed error    -83.68 …    -44.39 ″, |Δr| ≤    14.58 km
  Moon 1300–1400: signed error    -70.95 …    -35.00 ″, |Δr| ≤    12.81 km
  Moon 1400–1500: signed error    -57.45 …    -26.43 ″, |Δr| ≤    11.06 km
  Moon 1500–1600: signed error    -46.40 …    -19.71 ″, |Δr| ≤     9.59 km
  Moon 1600–1700: signed error    -34.37 …    -12.66 ″, |Δr| ≤     7.75 km
  Moon 1700–1800: signed error    -25.04 …     -7.97 ″, |Δr| ≤     6.08 km
  Moon 1800–1900: signed error    -14.95 …     -3.17 ″, |Δr| ≤     3.99 km
  Moon 1900–2000: signed error     -7.22 …      0.00 ″, |Δr| ≤     2.11 km
  Moon 2000–2100: signed error      0.02 …      6.61 ″, |Δr| ≤     1.99 km
  Moon 2100–2200: signed error      3.57 …     15.02 ″, |Δr| ≤     3.97 km
  Moon 2200–2300: signed error      6.27 …     22.48 ″, |Δr| ≤     6.11 km
  Moon 2300–2400: signed error     10.32 …     31.70 ″, |Δr| ≤     8.00 km
  Moon 2400–2500: signed error     14.92 …     39.78 ″, |Δr| ≤    10.00 km
  Moon 2500–2600: signed error     19.35 …     48.55 ″, |Δr| ≤    11.97 km
  Moon 2600–2700: signed error     25.14 …     58.32 ″, |Δr| ≤    14.08 km
  Moon 2700–2800: signed error     29.40 …     66.81 ″, |Δr| ≤    15.73 km
  Moon 2800–2900: signed error     36.78 …     78.24 ″, |Δr| ≤    17.75 km
  Moon 2900–3000: signed error     42.30 …     87.19 ″, |Δr| ≤    19.22 km
```

Every body except the Moon is already well inside main's precision budgets (Mercury 1.21″,
Neptune 4.9″, …) over 1800–2200, and inside 1.4″ over the full 1000–3000.

**Open (Moon):** the remaining error grows roughly linearly, about 10″ per century, so it is a
mean-motion and perigee-rate mismatch of about 6·10⁻⁹. Physics not yet modelled: lags in the
tidal response (DE440's k₂₀, k₂₁, k₂₂ with time lags, which shift perigee and node), physical
libration and the lunar core, and Earth's J₃ and J₄. Each will be added only with a measured gain.
This doesn't block modules 4–5 (planets, Sun). It caps the Moon in module 6 over the full
1000–3000 span unless resolved.

Cost: about 85 s CPU for the 1000–3000 run. It runs in `npm run rewrite:check`.
