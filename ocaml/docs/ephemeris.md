# Ephemeris: Sun, Moon, planets, Pluto, small bodies, lunar points (modules 5–7)

Spec: [formal/Spec/Ephemeris.lean](../../formal/Spec/Ephemeris.lean) (reconstruction identities,
first-order integration, retrograde flag), [formal/Spec/Orbit.lean](../../formal/Spec/Orbit.lean)
(Kepler state of equinoctial elements) and [formal/Spec/Moon.lean](../../formal/Spec/Moon.lean)
(apparent Moon, node and eccentricity-vector identities and rates). Derivation: [ocaml/gen/ephemeris_gen.ml](../gen/ephemeris_gen.ml).
Engine: [ephemeris_eval.ml](../lib/ephemeris_eval.ml), [ephemeris.ml](../lib/ephemeris.ml).
JS: the `ephemeris` namespace.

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
   integer × power of ten. Arguments no term uses are not shipped. The three components share
   one term list: each distinct argument combination is listed once with the coefficients of
   every component that has it, so the evaluator forms its complex product once (the Moon's 449
   terms are 307 combinations, Earth's 285 are 142; 15–20% less evaluation time). Module 4's nutation in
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
| Pluto | 424 | 1.77″ (1.28″) |
| Chiron (1800–2200) | 619 | 0.67″ |
| Ceres, Pallas, Juno, Vesta (1800–2200) | 496, 887, 821, 442 | 0.92″, 0.55″, 0.74″, 0.54″ |

The small bodies (2026-12-14) follow the same derivation with sub-arcsecond targets: Ceres and Vesta
0.25″, Pallas and Juno 0.12″, Chiron 0.35″, 16 identification rounds (their spectra are dense), the
inner planets and the large asteroids among the asteroids' perturbers (Pallas: 17″ → 6″), and one
base orbit per body over 1800–2200 at its own degree (Chiron 12), fitted beside the long-span mean
orbit that the other bodies' perturbation arguments use. Over 1600–2500 the same targets left
broadband residual the series cannot follow (Pallas 6.3″, Juno 5.2″, Chiron 3.2″), so the span is
main's `precise` span, 1800–2200.

### What was tried and dropped

- **Matching pursuit over a large candidate dictionary.** 1.8 MB of JS, with a generator taking hours.
- **Pure first-order theory with multi-epoch amplitudes.** Jupiter and Saturn floored at 150–380″,
  because second-order terms are missing.
- **The hybrid.** Analytic short-period terms plus oracle-fitted long-period ones: 8–15″ for Mars to
  Uranus.
- **Higher-degree element polynomials for the asteroids.** Degree 8 made Ceres and Vesta worse;
  Chiron needs 12 (on a 400-year span).
- **Segmented (B-spline) base orbits for the small bodies.** Ceres 61–114″ against 4.6″ for the
  global mean orbit at the same target: the series' arguments come from the global mean motions.

## The Moon (module 6)

- **Base orbit.** A circle in the J2000 ecliptic at the mean distance and the mean longitude L(T)
  (Legendre fit of the oracle's longitude). The residual ρ, ℓ, β is then the classical lunar
  series in log distance, longitude and latitude.
- **Arguments.** Module 4's Delaunay arguments D, l, l′, F (derived from the same oracle), with
  seeds up to order 4, plus the planets' mean longitudes.
- **Identification.** Lines are matched within half a frequency bin, which the dense lunar spectrum
  needs: up to order 8 in D, l, l′, F, sidebands of present terms, and planetary
  near-commensurabilities a λ₁ + b λ₂ (|a|, |b| ≤ 20) with low-order Delaunay arguments. The
  last family is where the great Venus term 18♀ − 16⊕ − l (13.5″, 271 years) comes from. Six
  rounds of 16 lines per component.
- **Time dependence.** The largest inequalities carry a time dependence up to cubic, because their
  amplitudes and phases drift over 2000 years.
- **Least squares** uses a fixed pseudo-random 60 000 of the 730 000 daily samples; residual
  spectra use all of them.
- **Apparent place.** G − τĠ: the Moon at t − τ seen from Earth at t plus annual aberration,
  whose τv⊕ terms cancel. Certified against the exact construction to 3e-4″. No Earth state is
  needed.

449 terms; against the oracle 5.7″ (1000–3000) and 3.7″ (1800–2200); against Horizons 2.97″ in
longitude and 0.97″ in latitude (main: 8″ and 1.4″).

## Lunar points (module 7)

- **Mean node and mean Lilith.** Module 4's Delaunay polynomials: Ω, and ϖ + 180° with
  ϖ = F + Ω − l. Rates are their derivatives. They agree with main to 0.6″ and 3.4″.
- **True node and true Lilith.** The osculating node and apogee of the Moon's geocentric orbit
  (μ = G(M⊕ + M☾)).
  - **Derivation.** From each daily oracle state, the generator forms the orbit normal's ecliptic
    projection and the eccentricity vector, in the mean ecliptic of date. Each is expressed in
    its own mean frame, S = z e^{−iφ̄} with φ̄ = Ω̄ or ϖ̄. S varies slowly, its terms are
    Delaunay combinations, and it is fitted like the bodies.
  - **Runtime.** The longitude is φ̄ + arg S exactly, which covers the apogee's ±30° swings near
    low eccentricity. The rate is φ̄̇ + (S_x Ṡ_y − S_y Ṡ_x)/|S|².
  - **Size.** 28 and 23 terms.
  - **Accuracy against JPL Horizons' osculating elements** (fixtures `moon_elements.json` and
    `moon_element_rates.json`):
    - true node within 56″, true Lilith within 1115″ (18.6′);
    - rates within 3.7e-3 and 9.0e-2 °/day.

    Main's true node is off by up to 1427″ (speed 0.17 °/day) and its true Lilith by up to 29°
    (speed 6 °/day).
- **Speed.** Mean and true points beat main: true node about 0.8×, true Lilith about 0.85× per
  call. The term loop and a four-argument table are the whole cost, and that sets the truncation.
  Lilith needs about 23 terms for a margin that survives a noisy bench; at 31 terms (526″) it sat
  at 0.93–1.04×. The more accurate settings measured were 69 and 74 terms, giving 12.8″ and 50.5″
  against Horizons at 1.7–2× main's time.
- **Physics check.** The exact rate identities ḣ = r × a and ė = (a × h + v × ḣ)/μ, with the Sun's
  tidal acceleration, are an independent state-based computation in the exam (not shipped): the
  series stay within 125″ (node) and 1800″ (apogee) of it over 1000–3000, their truncation, and
  the rates match Horizons to 0.1–0.2%.

## Engine (stage F)

- **Evaluation.** One fast sincos per argument, multiples by rotation (`Spec.Numerics.sinCosMul`),
  and each term as a product of complex exponentials.
- **Velocity.** Analytic: the Kepler velocity scaled to the actual λ̇, plus the drift of the slow
  elements in closed form (`Spec.Orbit.kepler_partials`: at fixed λ, ∂F/∂h = −cos F / R and
  ∂F/∂k = sin F / R, with the basis's p, q derivatives), plus the series' time derivative. One
  Kepler solve per body. It replaced a second solve as a one-day forward difference: positions
  identical, every planet 7–10% faster (2026-12-14, Venus 0.382 → 0.349 of main, Uranus 0.294 →
  0.247).
- **Kepler solver.** Halley steps on D = F − λ (no cancellation against a large λ), carrying
  (sin F, cos F) by rotation (angle addition, `Spec.Orbit.residual`): two sincos per solve instead of six,
  within 1.3e-14 rad of a converged Newton solve over e ≤ 0.45 (orbit exam). Planets 2–5% faster.
- **Light time and aberration** are applied in the inertial J2000 frame. Light time is a
  second-order step, certified against the exact fixed point at < 1e-5″. Only then is the
  geocentric vector rotated into the frame of date by module 4's precession, with (M g, M ġ + Ṁ g),
  so the frame's own motion during the light time never enters.
- **Retrograde flag.** The sign of x ẏ − y ẋ in the frame of date (`retrograde_iff`).
- **Shared work.** `getAllPositions` computes Earth's state and the frame once per date.

## Exam (ocaml/test/ephemeris, ocaml/js/test/ephemeris.test.mjs)

Against JPL Horizons (main's fixtures, 1800–2200), geocentric apparent positions. The fixtures'
IAU 1976/1980 frame is undone to compare positions, not conventions.

| Body | rows | longitude ″ (main) | latitude ″ (main) |
|---|---:|---:|---:|
| Sun | 123 | 0.118 (0.33) | 0.024 (0.16) |
| Moon | 123 | 2.954 (8.00) | 0.935 (1.40) |
| Mercury | 176 | 0.191 (1.21) | 0.072 (0.76) |
| Venus | 148 | 0.286 (0.61) | 0.095 (0.47) |
| Mars | 148 | 0.492 (1.24) | 0.070 (0.72) |
| Jupiter | 123 | 0.896 (1.43) | 0.076 (0.67) |
| Saturn | 123 | 0.446 (1.80) | 0.174 (1.10) |
| Uranus | 123 | 1.389 (3.60) | 0.202 (0.70) |
| Neptune | 123 | 1.844 (4.90) | 0.058 (0.38) |
| Pluto | 91 | 1.185 (3.40) | 0.344 (0.37) |
| Chiron (1950–2050) | 123 | 0.209 (21000) | 0.157 (2400) |

Every fixture row is read (until 2026-12-16 a line-based reader skipped the rows a formatter had
wrapped, which hid Neptune's and Uranus's worst rows). The precision gate is `budgets.json`
`precision`: 1.25 × these maxima, never above main's.

**Small bodies against Horizons** (`ocaml/test/small`, geometric geocentric directions, 1067 epochs
over 1800–2200): Chiron 0.67″, Ceres 0.37″, Pallas 0.58″, Juno 0.49″, Vesta 0.54″, each below
main's `celestine/precise` Chebyshev model (0.70″, 0.83″, 0.77″, 0.81″, 0.76″; main's default
small bodies are Keplerian, degrees off). The oracle itself is within 0.03–0.26″ of Horizons there.

**The local frame.** (u, v, w) is oriented by the Kepler velocity at fixed elements, as in the
generator; the full rate (with the slow elements' drift) moves u. Orienting it by the full
velocity tilted the frame by the drift: under 0.1″ for the planets, about 1″ for Chiron's
degree-12 elements.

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

- **Size.** The small bodies are the largest records (442–887 terms, ≈ 6–10 KB gzipped each):
  sub-arcsecond small bodies cost ≈ 30 KB of the ephemeris, about what main's `celestine/precise`
  costs (30.7 KB). Dropping small time modulations saved 0.2 KB gzipped but cost up to 0.19″
  (Neptune), so it was not kept.

## API (the `ephemeris` namespace)

All inputs are Julian Dates TT (the observation functions take UT1), angles in degrees and
distances in AU.

- **Positions.** `getXPosition`, `getPosition`, `getAllPositions` (a plain object keyed and typed by
  the bodies asked: `const { Sun, Moon } = getAllPositions(jd, ['Sun', 'Moon'])`; main returned a
  Map and had a second `getAllPositionsObject`), `isRetrograde`, `Planet`, `DEFAULT_BODIES`.
  Each `getXPosition` has its own engine entry point (`Ephemeris.sun_position`, `moon_position`,
  `body_position`, the same computation as `position`), so importing one body keeps only that
  body's series and Earth's: about 10 KB gzipped instead of the whole model.
- **Lunar points.** `getMeanNode`, `getTrueNode`, `getMeanLilith`, `getTrueLilith`.
- **Orbits.** `getHeliocentricPosition` (frame `'date'` or `'j2000'`), `getOrbitalElements`,
  `getLunarArguments`, `keplerAnomalies` (the certified solver of `Spec.Orbit`),
  `getSupportedRange`.
- **Observation** ([observe.md](observe.md)). `observe`, `getPhase`, `getMoonPhase`,
  `getAngularSeparation`, `getDiskRadius`, `horizonAltitude`.

Main's per-body helpers with mixed units and its constant objects are replaced by these; the
list and reasons are in REWRITE.md (behaviour changes).
