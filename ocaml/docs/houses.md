# Houses (module 9)

Spec: [formal/Spec/Houses.lean](../../formal/Spec/Houses.lean). Engine: [houses.ml](../lib/houses.ml).
Root namespace `houses` (the package has one entry, `celestine`) (main's names and signatures). Inputs: none. This module is pure
spherical geometry in the sidereal angle θ (RAMC = local sidereal time), the obliquity ε and the
latitude φ.

## Geometry → Lean → runtime

An ecliptic point is `ecl ε λ = (cos λ, cos ε sin λ, sin ε sin λ)`. Each angle and quadrant cusp is
the intersection of the ecliptic with a great circle of pole p. That intersection is one atan2,
`λ = atan2(p.x, −(p.y cos ε + p.z sin ε))` (`dot_ecl_lon`). Of the two antipodal points, a stated
side picks one (`cut_unique`).

| Piece | Runtime form | Lean |
|---|---|---|
| MC | `atan2(sin θ, cos ε cos θ)` | `mc`, `mc_spec` (upper meridian), `mc_unique` |
| RAMC from a given MC | `(cos θ, sin θ) ∝ (cos MC, cos ε sin MC)`, one normalisation and no atan | `mc_ra` |
| ASC | `atan2(cos θ, −(sin θ cos ε + tan φ sin ε))` | `asc`, `asc_on_horizon`, `asc_east`, `asc_spec` |
| Regiomontanus | `houseCusp ε θ (sin a) (cos a) (tan φ cos a)`, a = 60°, 30°, −30°, −60° | `regio`, `regio_pole`, `regio_eq`, `regio_spec` |
| Campanus | `houseCusp ε θ (sin a) (cos a cos φ) (cos a sin φ)` | `campanus`, `campanus_pole`, `campanus_spec` |
| Quadrant of a cusp | altitude side `sin a · k`, azimuth side `cos a · k` | `house_alt`, `house_az` |
| Koch | ASC at θ + j(30° + D), D = asin(tan φ tan ε sin θ)/3 | `koch`, `semiArcMC`, `koch_runtime`, `asc1_eq`, `ecl_decl` |
| Placidus | RA α = c + (m/3) asin(q sin α), q = tan φ tan ε | `placidusMap`, `placidus_trisection` |
| ″ existence, uniqueness | contraction m\|q\|/3 ≤ 2\|q\|/3 < 1 | `placidus_lipschitz`, `placidus_exists_unique`, `placidus_iterate` |
| ″ runtime equation | sin 3u = q sin(c + m u), \|u\| ≤ π/6, sign change at ±π/6 | `placidus_u_iff`, `placidus_u_of_fixed`, `placidus_bracket` |
| ″ no trig per step | t = tan(u/2): sin u = 2t/(1+t²), cos u = (1−t²)/(1+t²) | `sin_two_arctan`, `cos_two_arctan`, `bracket_t` |
| Equal, Whole Sign, Porphyry | closed forms on `normDeg` | `equal`, `wholeSign`, `wholeSign_first`, `sep`, `porphyry` |

`houseCusp ε θ u v w = atan2(sin θ u + cos θ v, cos ε (cos θ u − sin θ v) − sin ε w)`. Both systems
use house circles through the north point of the horizon. Their anchor sits at angle a from the
east point, toward the upper meridian (Regiomontanus) or toward the zenith (Campanus). The 30° and
60° offsets are literal sines and cosines (√3/2, 1/2), so the four cusps need no trig beyond the
frame.

## Polar convention (exact)

`k = cos ε + tan φ sin ε sin θ`. `asc_east` proves that `(east · ASC) · r = k`, with r > 0. The ASC
formula therefore returns the rising point iff k > 0, and `nonpolar_k` proves k > 0 for
|φ| < 90° − ε. Inside the polar circles, where k < 0, it returns the setting point. That is main's
convention and ERFA's `pole × zenith` (the fixture generator), kept on purpose. The Regiomontanus
and Campanus cusps flip with it (`house_alt`, `house_az`), so the ring stays consistent with main.
Placidus and Koch return Porphyry for |φ| ≥ 90° − ε, the bound at which |q| < 1 (`nonpolar_q`)
fails. This matches main, except that main also calls `console.warn` and the rewrite does not.
`calculateAscendant` and `calculateAngles` throw at |φ| ≥ 90°, with main's message.

## Tricks

- One atan2 per angle or cusp. Quadrant offsets use angle addition with literal constants. cos ε
  is `√((1 − sin ε)(1 + sin ε))`. The quadrant systems recover RAMC from MC with one sqrt
  (main uses tan, atan, cos and a quadrant fix).
- Placidus: safeguarded Newton in t = tan(u/2). There is no transcendental call per step, and one
  atan2 per cusp gives the longitude. Up to 8 Newton steps are taken while they stay in the bracket
  [−tan 15°, tan 15°]. Pure bisection follows, so the worst case is 63 residual evaluations with a
  bracket below 6e-17. Over 577,440 solves, up to 1e-9° inside the polar circle at ε = 23.44° and
  30°, the mean was 3.83 evaluations. 108 solves (0.02%, all within 1e-9° of the circle) used the
  bisection fallback.
- Main/Swiss instead iterate a pole height with about 10 transcendental calls per step and stop at
  steps below 1/360000°.
- Transcendental calls per query: MC 4, ASC 5, angles 6, Regiomontanus 8, Campanus 9, Placidus 8,
  Koch 11.

## Exam (native `ocaml/test/houses`, JS `ocaml/js/test/houses.test.mjs`)

- ERFA: 208 rows (gmst82 + obl80 rebuilt bit for bit). Max error: ASC 1.24e-11°, MC 1.23e-11°.
- Oracles: an explicit 3-D great-circle construction for ASC, MC, Regiomontanus and Campanus.
  Placidus is bisection on the semi-arc definition through arccos. Koch is the ASC at θ + j·SA/3,
  with SA from the MC point's declination.
- Grid: 25,200 frames, θ in 1° steps × 24 latitudes (down to 1e-9° inside the circle) × ε =
  5°, 23.44°, 30°. Max error against the oracles:

| System | max error |
|---|---:|
| ASC / MC | 1.8e-12° / 5.7e-14° |
| Regiomontanus | 4.0e-13° |
| Campanus | 2.3e-13° |
| Placidus | 2.1e-12° |
| Koch | 2.7e-11° |

- Every frame passes the structural checks: a monotone cusp ring for all quadrant systems below
  the polar circles (tested, not proven), cusp 1 = ASC, cusp 10 = MC, and opposite cusps
  differing by 180°. The polar ASC, Regiomontanus and Campanus conventions hold at 2,520
  frames: 778 of them with k < 0, at latitudes from 66.57° to 89.99°.
- Main: a seeded sweep of 20,000 frames (|φ| < 89°) is equal within 1e-9°, with two exceptions
  where main is wrong:
  - Main's Placidus stops its iteration at steps below 1/360000°. It is off by up to 2.3e-6°
    (bound 2/360000°). A sample of these cusps is checked against the oracle.
  - Main's `Asc1` snaps results within about 1.6e-4°/sin x of 0°, 90°, 180° or 270° onto those
    values (or onto ±1/360000°). Measured over 200,000 frames, this is off by up to 1.6e-4°
    (Regiomontanus, Campanus, Placidus) and 8.8e-4° (Koch). Every such cusp is checked: ours
    matches the oracle within 1e-9°, and main's is farther from it.

## Measured (`node scripts/rewrite/bench.mjs houses`, arm64 macOS, Node 24, 2026-12-12)

| Workload | main ns/call | rewrite ns/call | ratio |
|---|---:|---:|---:|
| calculateMidheaven | 27.1 | 17.8 | 0.658 |
| calculateAscendant | 40.5 | 29.2 | 0.710 |
| calculateAngles | 77.2 | 38.5 | 0.500 |
| placidusHouses | 1851.1 | 220.7 | 0.119 |
| placidusHouses (\|φ\| 60–65°) | 2928.9 | 271.0 | 0.093 |
| kochHouses | 339.3 | 108.0 | 0.316 |
| regiomontanusHouses | 309.9 | 84.5 | 0.273 |
| campanusHouses | 311.9 | 83.3 | 0.270 |
| porphyryHouses | 103.6 | 46.6 | 0.450 |
| equalHouses | 92.8 | 10.0 | 0.106 |
| wholeSignHouses | 33.1 | 10.0 | 0.302 |

Size (min / gzip-9 bytes):

| Import | main | rewrite |
|---|---:|---:|
| calculateAngles | 692 / 399 | 662 / 423 |
| placidusHouses | 2405 / 1121 | 1559 / 871 |
| kochHouses | 1825 / 887 | 1165 / 625 |
| regiomontanusHouses | 1284 / 616 | 840 / 451 |
| shared surface (10 functions) | 4615 / 1861 | 3958 / 1617 |

Obliquity lives in `time` (`meanObliquity(jd)`, `trueObliquity(jd)`). Not ported: `calculateHouses`,
`calculateAnglesOnly` and `calculateMultipleSystems`, which need obliquity; and main's utilities,
validation and constants (compatibility layer, module 13).
