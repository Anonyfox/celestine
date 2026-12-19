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
| Moon's figure (J₂ about the pole, C₂₂ on the body axes) in the Cassini orientation derived from the integrated orbit | `Figure.field`, `Figure.locked` | optical libration included; physical libration dynamics omitted |
| Lagged Earth tides raised by Moon and Sun: zonal, diurnal and semidiurnal bands | `band0..2`, `addition_theorem`, `homogeneous_gradient` | ṅ is an output |
| Tides raised on the Moon by Earth (k₂ₘ, lag) | same machinery, one full P₂ band | acts through the eccentricity |
| Sun's J₂ on every body, with reaction, about the IAU solar pole | `quad` | Mercury 0.054″ → 0.015″ (1800–2200) |

Irreducible inputs: DE440 GM of 27 massive bodies and one barycentric ICRF state per body at
JD 2451545.0 TDB from JPL Horizons (DE441 and JPL small-body solutions):
[`ocaml/gen/inputs/epoch_states.tsv`](../gen/inputs/epoch_states.tsv), fetched by
`scripts/fixtures/fetch-dynamics-inputs.mjs`. Bodies: the Sun; Mercury, Venus, Earth and Moon; the
Mars to Pluto system barycentres; Chiron (massless); and the 16 most massive asteroids. Constants in
[`earth_rotation.ml`](../lib/inputs/earth_rotation.ml): Earth and lunar figure and tide constants
from the DE440 header (J2E, J2M, C22M, K2E0/1/2, orbital lags TAUE0/1/2, rotational lags
TAUER1/2, K2M, TAUM) and the Sun's J2SUN and ASUN; the Sun's pole from IAU WGCCRE 2015. Also C/MR², the spin rate, the radii, the Cassini inclination of the lunar
equator, and the obliquity at J2000.

Each effect was added because the exam showed it was needed (Moon, max geocentric error):

| Model step | 1900–2100 | 1000–3000 | integrator step |
|---|---:|---:|---|
| Newton + solar Schwarzschild | 982″ | — | 0.125 d |
| + Earth J₂ and spin axis | 212″ | 2,210″ | 0.125 d |
| + full EIH 1PN | 33″ | 314″ | 0.125 d |
| + Moon's locked figure | 7.2″ | 113″ | 0.125 d |
| figure in Cassini orientation from the orbit (3b) | 2.1″ | 73″ | 0.125 d |
| along-track tide → lagged Earth tides (DE440 constants) | 2.2″ | 75″ | 0.125 d |
| integrator converged (0.0625 d; 0.03125 d changes < 3″) | 1.8″ | 33″ | 0.0625 d |
| + tides on the Moon (k₂ₘ) | **1.9″** | **24.6″** | 0.0625 d |

Two findings along the way:
- **Tides cross-check:** the lagged-tide law with DE440's Love numbers and lags reproduces the
  simple along-track model built from the LLR ṅ to within a few ″ over 1000 years. That is an
  independent confirmation of the ṅ module 2 uses for ΔT.
- **Orientation:** orienting the Moon's figure from a separate mean-longitude polynomial gave a
  spurious secular figure torque, because the two drift apart, and diverged after 2200. Deriving the
  orientation from the integrated orbit removes it.

## Oracle (stage O)

Eighth-order Störmer–Cowell on all positions, with the spin axis by Adams–Bashforth on the same
step. The start uses RK4 at h/8. The step is h = 0.0625 day. At 0.5 day the explicit method is unstable for the Moon (ω·h ≈ 0.115),
and the attic never met this because it merged Earth and Moon. At 0.125 day the Moon's phase
error compounds to about 40″ by 1000 or 3000 CE, which a ±100-year halving check under-reports.
0.0625 day is converged: halving it changes the Moon by less than 3″ over 1000–3000.
Every exam epoch lies on the step grid, so nothing is interpolated.

- Newtonian energy drift over 100 years: 1.2e-12 (relative).
- Step halving (0.0625 → 0.03125 day) moves the Moon by at most 0.07″ per century, gated at
  < 0.1″ per century.

## Model error against JPL Horizons

Geocentric direction error over 5,333 epochs at 137-day spacing, 1000–3000 (the small bodies use
2,400 epochs over 1600–2500, which is the Horizons span):

| Body | geocentric max ″ 1000–3000 | max ″ 1800–2200 | max ″ 1900–2100 | RMS ″ | epochs |
|---|---:|---:|---:|---:|---:|
| Sun | 0.145 | 0.010 | 0.004 | 0.053 | 5333 |
| Moon | 25.839 | 3.854 | 1.872 | 9.294 | 5333 |
| Mercury | 0.275 | 0.015 | 0.005 | 0.073 | 5333 |
| Venus | 0.171 | 0.010 | 0.004 | 0.059 | 5333 |
| Mars-system | 1.404 | 0.281 | 0.059 | 0.164 | 5333 |
| Jupiter-system | 0.148 | 0.026 | 0.013 | 0.057 | 5333 |
| Saturn-system | 0.035 | 0.002 | 0.001 | 0.009 | 5333 |
| Uranus-system | 0.125 | 0.026 | 0.010 | 0.062 | 5333 |
| Neptune-system | 0.568 | 0.072 | 0.043 | 0.249 | 5333 |
| Pluto-system | 0.557 | 0.102 | 0.023 | 0.255 | 5333 |
| Chiron | 0.025 | 0.004 | 0.001 | 0.004 | 2400 |
| Ceres | 0.254 | 0.104 | 0.050 | 0.085 | 2400 |
| Pallas | 0.093 | 0.033 | 0.015 | 0.019 | 2400 |
| Juno | 0.029 | 0.010 | 0.004 | 0.006 | 2400 |
| Vesta | 0.108 | 0.047 | 0.023 | 0.033 | 2400 |

Moon by century (signed along-track error, distance error):

```
  Moon 1000–1100: signed error     -5.31 …     -3.73 ″, |Δr| ≤     0.46 km
  Moon 1100–1200: signed error     -5.99 …     -4.52 ″, |Δr| ≤     0.55 km
  Moon 1200–1300: signed error     -6.34 …     -5.05 ″, |Δr| ≤     0.61 km
  Moon 1300–1400: signed error     -6.44 …     -5.19 ″, |Δr| ≤     0.61 km
  Moon 1400–1500: signed error     -6.36 …     -4.93 ″, |Δr| ≤     0.62 km
  Moon 1500–1600: signed error     -5.93 …     -4.33 ″, |Δr| ≤     0.56 km
  Moon 1600–1700: signed error     -5.30 …     -3.61 ″, |Δr| ≤     0.54 km
  Moon 1700–1800: signed error     -4.22 …     -2.55 ″, |Δr| ≤     0.41 km
  Moon 1800–1900: signed error     -3.10 …     -1.46 ″, |Δr| ≤     0.31 km
  Moon 1900–2000: signed error     -1.54 …      0.00 ″, |Δr| ≤     0.16 km
  Moon 2000–2100: signed error      0.00 …      1.87 ″, |Δr| ≤     0.19 km
  Moon 2100–2200: signed error      1.61 …      3.85 ″, |Δr| ≤     0.39 km
  Moon 2200–2300: signed error      3.29 …      6.29 ″, |Δr| ≤     0.66 km
  Moon 2300–2400: signed error      5.17 …      8.62 ″, |Δr| ≤     0.92 km
  Moon 2400–2500: signed error      7.02 …     11.39 ″, |Δr| ≤     1.18 km
  Moon 2500–2600: signed error      9.22 …     14.07 ″, |Δr| ≤     1.51 km
  Moon 2600–2700: signed error     11.26 …     16.92 ″, |Δr| ≤     1.83 km
  Moon 2700–2800: signed error     13.60 …     19.83 ″, |Δr| ≤     2.15 km
  Moon 2800–2900: signed error     15.70 …     22.40 ″, |Δr| ≤     2.50 km
  Moon 2900–3000: signed error     18.18 …     25.84 ″, |Δr| ≤     2.93 km
```

Every body except the Moon is already well inside main's precision budgets (Mercury 1.21″,
Neptune 4.9″, …) over 1800–2200, and inside 1.4″ over the full 1000–3000.

**Remaining (Moon):** at most 1.9″ over 1900–2100 and 3.8″ over 1800–2200. Over 1000–3000 the
error grows to 24.6″ by 3000, roughly 1.3″ per century plus 0.1″/cy². Physics not modelled:
physical libration dynamics and the lunar core (DE441 integrates both, with initial libration
angles in its header), and Earth J₃/J₄. For scale, an uncertainty of ±30 s in ΔT around 1000 CE
corresponds to about ±16″ in the Moon for a UT-based chart.

Cost: about 72 s CPU for the 1000–3000 run, plus about 25 s for the halving and energy checks.
All of it runs in `npm run test:engine` (`npm run test:exam` for the full density).
