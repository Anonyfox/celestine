# Ephemeris: Sun, planets, Pluto, small bodies (module 5)

Spec: [formal/Spec/Ephemeris.lean](../../formal/Spec/Ephemeris.lean) (reconstruction identities,
first-order integration, retrograde flag) and [formal/Spec/Orbit.lean](../../formal/Spec/Orbit.lean)
(Kepler state of equinoctial elements). Derivation: [ocaml/gen/ephemeris_gen.ml](../gen/ephemeris_gen.ml).
Engine: [ephemeris_eval.ml](../lib/ephemeris_eval.ml), [ephemeris.ml](../lib/ephemeris.ml).
JS: `celestine/ephemeris`.

## Representation

Every body's heliocentric position in the mean ecliptic and equinox of J2000 is

    P = |K| e^ρ (cos β (cos ℓ u + sin ℓ v) + sin β w)

K is the Kepler state of polynomial mean equinoctial elements, and (u, v, w) are its radial,
along-track and normal unit vectors. ρ, ℓ and β are each a degree-4 polynomial plus terms
`(A + A′T/10) cos θ + (B + B′T/10) sin θ`, where θ is an integer combination of mean longitudes
(planets and the four largest asteroids; for Earth also the Moon's Delaunay arguments D, l, l′, F).

The Kepler orbit carries all of the elliptic motion, which a VSOP-style series spends dozens of
terms per planet re-expanding. Because ρ is a log radius and ℓ, β are angles, a large along-track
displacement such as the great inequality leaves no quadratic cross terms
(`Spec.Ephemeris.curvilinear_norm`).

## Derivation (stage D, about 10 min at build time, parallel)

1. **Oracle.** The N-body oracle (module 3) is integrated over ±1000 years, and heliocentric states
   are sampled in the J2000 ecliptic. The cadence is 4 days for Earth, 5 for Mercury and Venus,
   10 for Mars, and 20–40 for the outer bodies.
2. **Mean elements.** These are Legendre polynomials of the osculating elements.
3. **Arguments from physics: first-order perturbation theory.** For each body and perturber, the
   Gauss rates `dE/dt = (∂E/∂v)·F` are computed on the two mean Kepler orbits over a 64×64 grid of
   the two mean longitudes. These are Fourier-transformed and integrated term by term: δE = c/(iν),
   and the mean-motion change adds a second integral to λ with ν² below
   (`first_order_term`, `second_integral_term`). Each term seeds θ and its orbit-frame sidebands
   θ ± λ and θ ± 2λ (the latter ∝ e). The self harmonics 1–4 λ correct the base orbit.
4. **Amplitudes from the oracle.** The three components share one basis and are solved jointly by
   least squares, so second-order and three-body effects land in the amplitudes. Large terms get a
   linear time modulation.
5. **Residual lines.** Lines left in the residual spectrum are identified as the lowest-order
   integer combination within a quarter of the frequency resolution. Candidates are the body's own
   longitude with up to two others, or a present argument ± a slow one (the great-inequality
   sidebands). Identification uses each argument's average rate over the span. Three rounds.
6. **Truncation and quantization.** Terms are cut below a fraction of the body's heliocentric limit:
   main's demonstrated geocentric precision times Δ_min/r. Earth's limit is set by Venus at
   inferior conjunction. Each component is refitted on its own terms, and the coefficients are
   quantized to tolerance/8. The shipped integers are re-measured on every sample.
7. **Emission.** Polynomials carry only their meaningful digits: the coefficient of Tᵒ is rounded
   to 1e-11/10ᵒ (relative for a), or tolerance/80 for the residual polynomials, and printed as
   integer × power of ten. Arguments no term uses are not shipped. Module 4's nutation in
   longitude is emitted in the same series format (1e-6″), so one evaluator serves bodies and
   nutation; that keeps module 4's unrolled nutation code out of the ephemeris bundle and gives
   the nutation rate analytically.

| Body | terms | heliocentric max, 1000–3000 (1800–2200) |
|---|---:|---:|
| Mercury | 146 | 0.83″ (0.68″) |
| Venus | 185 | 0.26″ (0.11″) |
| Earth | 285 | 0.25″ (0.18″) |
| Mars | 337 | 1.04″ (0.51″) |
| Jupiter | 242 | 1.86″ (1.12″) |
| Saturn | 294 | 1.14″ (0.59″) |
| Uranus | 169 | 1.68″ (1.22″) |
| Neptune | 103 | 1.68″ (1.68″) |
| Pluto | 424 | 1.95″ (1.14″) |
| Chiron (1600–2500) | 341 | 2848″ |
| Ceres, Pallas, Juno, Vesta (1600–2500) | 34, 106, 55, 16 | 108″, 378″, 285″, 170″ |

### What was tried and dropped

- **Matching pursuit over a large candidate dictionary.** 1.8 MB of JS, with a generator taking hours.
- **Pure first-order theory with multi-epoch amplitudes.** Jupiter and Saturn floored at 150–380″,
  because second-order terms are missing.
- **The hybrid.** Analytic short-period terms plus oracle-fitted long-period ones: 8–15″ for Mars to
  Uranus.
- **Higher-degree element polynomials for Chiron.** No gain; edge oscillation for the asteroids.

## Engine (stage F)

- **Evaluation.** One fast sincos per argument, multiples by rotation (`Spec.Numerics.sinCosMul`),
  and each term as a product of complex exponentials.
- **Velocity.** Analytic: the Kepler velocity scaled to the actual λ̇, plus the drift of the slow
  elements (one extra Kepler solve), plus the series' time derivative.
- **Light time and aberration** are applied in the inertial J2000 frame. Light time is a
  second-order step, certified against the exact fixed point at < 1e-5″. Only then is the
  geocentric vector rotated into the frame of date by module 4's precession, with (M g, M ġ + Ṁ g),
  so the frame's own motion during the light time never enters.
- **Retrograde flag.** The sign of x ẏ − y ẋ in the frame of date (`retrograde_iff`).
- **Shared work.** `getAllPositions` computes Earth's state and the frame once per date.

## Exam (ocaml/test/ephemeris, ocaml/js/test/ephemeris.test.mjs)

Against JPL Horizons (main's fixtures, 1800–2200), geocentric apparent positions. The fixtures'
IAU 1976/1980 frame is undone to compare positions, not conventions.

| Body | longitude ″ (main) | latitude ″ (main) |
|---|---:|---:|
| Sun | 0.115 (0.33) | 0.024 (0.16) |
| Mercury | 0.181 (1.21) | 0.074 (0.76) |
| Venus | 0.289 (0.61) | 0.095 (0.47) |
| Mars | 0.490 (1.24) | 0.070 (0.72) |
| Jupiter | 0.896 (1.43) | 0.078 (0.67) |
| Saturn | 0.446 (1.80) | 0.167 (1.10) |
| Uranus | 1.314 (3.60) | 0.202 (0.70) |
| Neptune | 1.192 (4.90) | 0.058 (0.38) |
| Pluto | 1.113 (3.40) | 0.332 (0.37) |
| Chiron | 1178 (21000) | 239 (2400) |

**Speed and retrograde.** Over 1000–3000 every 1.7 days (430 000 samples per body), the analytic
speed agrees with a central difference within 2.3e-6 °/day, and the retrograde flag never
disagrees.

**Against main's build.** Agreement within main's precision plus the frame difference; retrograde
flags agree away from stations.

## Cost against main

- **Speed.** Cold per call, faster on every workload: 0.37–0.90× main's time
  (scripts/rewrite/workloads/ephemeris.mjs).
- **Size.** 96 KB minified / 34 KB gzip for the whole entry, against main's 62 / 25 KB: 1.37× main
  gzipped. About 2870 terms, a quarter of them Pluto's and Chiron's. The code alone is 5.9 KB
  gzipped (main's 8.7 KB).

### Open

- **Chiron.** Its period wanders with its Saturn and Uranus encounters beyond what degree-4 mean
  elements follow, so a quasi-periodic series converges slowly (341 terms for 2848″). It needs its
  own base orbit.
- **Size.** Pluto (424 terms) and Chiron (341) are the largest records. A better base orbit for
  both is the lever. Dropping small time modulations saved 0.2 KB gzipped but cost up to 0.19″
  (Neptune), so it was not kept.
