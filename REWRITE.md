# The rewrite: plan, ladder, status

Rules: [AGENTS.md → The rewrite](AGENTS.md#the-rewrite-branch-ocaml-rewrite--read-this-first).
This file is the single source of truth for *what is next*. Work on the first unticked rung only.
Tick a box only when `npm run rewrite:check` is green for it.

## Layout

```
formal/Spec/<Module>.lean   P + D + F math: equations, transformations, bounds. `lake build` green.
ocaml/lib/inputs/           irreducible physical inputs (library celestine.inputs), each sourced.
ocaml/gen/inputs/           measured records used by generators (e.g. USNO ΔT), each sourced.
ocaml/gen/                  generators deriving the shipped data (ocaml/lib/*_data.ml,
                            delta_t_record.ml, committed) from the inputs.
scripts/rewrite/regen.mjs   re-derives the committed data and compares it byte for byte (≈ 25 min);
                            no build runs a generator.
ocaml/lib/                  the fast engine (F). One module per spec; cites Lean names.
ocaml/oracle/               slow faithful solver (O): the N-body model. Never shipped.
ocaml/test/fixtures/        reference data for the exam, from committed fetch scripts. Never shipped.
ocaml/js/                   Melange bindings, entries.mjs, build.mjs, .d.ts, JS tests.
ocaml/docs/<module>.md      one page: equations → derivation → tricks (with sources) → measurements.
scripts/rewrite/            rewrite:check gate, cold-per-call bench vs main, size, fixture fetchers.
src/                        main's TypeScript: untouched baseline until cutover.
```

## Definition of done for a module

1. **P:** equations and domain in Lean; inputs file with sources and uncertainties.
2. **O:** test-only solver; conservation checks; model error measured against the full reference set.
3. **D:** each transformation proven in Lean or certified against O over the whole domain; any
   generator is deterministic from inputs.
4. **F:** engine implements D; per-query transcendental count recorded; analytic rates; native
   and JS agree.
5. **Exam:** full reference set; error ≤ model error + D/F bounds; retrograde flags and event
   directions exact everywhere.
6. **Beat main:** JS cold-per-call median < main on every comparable workload; size recorded.
7. Doc page updated, box ticked, one commit with before/after numbers.

A module may land **F₀ = slow but correct** first (stages P, O, D-trivial) and then go through
F₁, F₂, … where each step is a proven equivalence with a measured speedup. Ticking requires item 6.

## Commands

| Command | What | Time |
|---|---|---:|
| `npm run rewrite:check` | static lint, Lean, `dune build @default @runtest` (fast exam tier), JS build + tests, size, bench vs main | ≈ 6 min (bench ≈ 5) |
| `npm run rewrite:check -- --no-bench` | the same without the bench | ≈ 1 min |
| `npm run rewrite:check -- --exam` | adds `dune build @exam`: full-density certificates and the oracle's model error | +8 min |
| `node scripts/rewrite/regen.mjs [--write]` | re-derives the committed data and compares it; `--write` accepts | ≈ 25 min |
| `node ocaml/js/build.mjs --package <dir>` | the published package (root ES module graph, CJS bundle, types) | seconds |

CI (`.github/workflows/ci.yml`) runs the full gate on every change and the expensive parts only when their inputs change.

## The ladder (bottom up)

### 0. Skeleton and gate — [x] done
Lean project (Lean v4.24.0, no dependencies: the spec stands on `formal/Spec/Reals.lean`), dune + Melange + esbuild (ESM chunks, CJS), `rewrite:check`
(no sorry/axiom/admit; engine lint: spec citation, no test data, no caches/lazy/Atomic/top-level
refs, >64 float literals need a source header; lake; dune tests; JS tests; size; bench vs main).

### 1. Numerics — [x] done ([docs](ocaml/docs/numerics.md))
normDeg/signedDeg (exact-remainder runtime form), Horner, sin/cos multiples by rotation.
Extend here when a later module needs a shared kernel (Laplace-coefficient recurrences, minimax
atan2, Estrin), not before.

### 2. Time scales — [x] done ([docs](ocaml/docs/time.md))
- P: proleptic calendar arithmetic (pure math). TT as the dynamical time. TDB−TT from the
  relativistic clock rate along Earth's orbit: dTDB/dTT − 1 = (U + v²/2)/c² − L_C. A first-order
  closed form from Earth's elliptic orbit, refined later from module 3's Earth. UT1 from Earth's
  rotation: tidal spin-down tied to lunar orbital angular momentum through angular-momentum
  conservation (input: lunar tidal acceleration ṅ from lunar laser ranging), glacial isostatic
  adjustment (input: J̇₂), and the core–mantle residual (see D3).
  Earth Rotation Angle is linear in UT1 by definition.
- Beat: `time.toJulianDate.x64`, `fromJulianDate`, `deltaT`. Exam: USNO/IERS ΔT, ERFA.
- Lift: `attic/formal/Celestine/Calendar`, `DeltaTInverse`, `Principles/AstroTime`.

### 3. Solar-system dynamics (the heart: P + O) — [x] done ([docs](ocaml/docs/dynamics.md))
- P: N-body Newtonian gravity for the Sun, planets, Moon, Pluto and the five small bodies;
  first post-Newtonian terms; Earth J₂ and the Moon's figure; tidal dissipation producing the
  lunar secular acceleration. Inputs: DE440 GMs, barycentric states at one epoch, J₂, k₂, time
  lag, Earth and Moon radii. About 1.5 KB.
- O: Taylor or Störmer integrator from the epoch over 1000–3000, test-only.
  Exam: O against Horizons grids gives the model error per body.
- Lift: `attic/formal/Principles/{Interactions,Taylor,System,Remainder,Sharing,Relativity,
  PostNewtonian,Binary,Quadrupole,Locked,Tide*}` and `attic/ocaml/bench/propagation`.
- No public API yet; modules 4–7 build on it.
- Result: all bodies except the Moon are within 0.11″ over 1900–2100 and within 1.4″ over
  1000–3000. Moon: 1.9″ over 1900–2100, 3.8″ over 1800–2200, 24.6″ over 1000–3000.
- 3b (done): the figure in a Cassini orientation derived from the orbit, lagged Earth tides
  (DE440 constants), tides on the Moon, and the integrator converged at 0.0625 d.
- 3c (parked): physical libration dynamics and the lunar core, if module 6's error budget needs
  them beyond 2500.

### 4. Frames and Earth orientation — [x] done ([docs](ocaml/docs/frames.md))
- P: precession of the equator from the solar and lunar torque on an oblate Earth (input:
  dynamical ellipticity H); precession of the ecliptic from module 3's Earth orbit; nutation as
  the forced response to the lunar and solar arguments from module 3 (rigid Earth first, then
  the non-rigid transfer function with Earth-interior inputs); obliquity; aberration from Earth's
  velocity; light time. Sidereal time = ERA + accumulated precession.
- Exam: ERFA precession, nutation and sidereal values. The IAU series are *checks*, not inputs.
- [x] Non-rigid Earth (2026-12-16): each rigid-Earth term, split into prograde and retrograde
  circular motions of the pole, goes from the momentum axis to the figure axis (1 − (A/C)ω) and
  through Mathews, Herring & Buffett (2002) eq. (42) with their Table 6 resonances
  (`Spec.Frames.transfer`, `recombine_circular`, `figureFromMomentum_spec`). Δψ against IAU 2000A
  0.134″ → 0.0094″ (1800–2200), the 18.6-year term 17.2069″ against 17.2064″; Chiron's station
  times against Horizons 645 s → 165 s. Left out, each below 0.2 mas: MHB's Table 7 corrections,
  nonlinear terms, geodesic nutation.

### 5. Sun, planets, Pluto, small bodies (D + F) — [x] done ([docs](ocaml/docs/ephemeris.md))
- D: mean Kepler orbit + orbit-frame series (ρ, ℓ, β) whose arguments come from first-order
  perturbation theory and residual lines, amplitudes by least squares against the oracle. Every
  body beats main against Horizons; faster on every workload; 1.37× main's size gzipped (within
  the 2× Fox accepted).
- Small bodies (2026-12-14, Fox: "Yes, derive them"): Chiron, Ceres, Pallas, Juno, Vesta over
  1800–2200 within 0.37–0.69″ of Horizons geocentric, each below main's `celestine/precise`
  Chebyshev model (0.70–0.83″); they were 108–3100″. Cost ≈ 30 KB gzipped, about main's precise:
  the ephemeris is 72.6 KB against main's ephemeris + precise 51.8 KB (1.40×).
- F: one sin/cos per fundamental argument; analytic velocity; retrograde flag from the sign of
  x·ẏ − y·ẋ (main uses three evaluations and a finite difference, `precision.ts:348`).
- Beat: `getMercuryPosition`, `getPlutoPosition`, `ephemeris.getAllPositions` (ten bodies), precise
  small bodies.

### 6. Moon (D + F) — [x] done ([docs](ocaml/docs/ephemeris.md))
Main problem in Delaunay arguments (Hill–Brown), plus planetary, figure and tidal terms derived
from module 3. One sin/cos each for D, l, l′, F; multiples by rotation. Beat: `getMoonPosition`.

### 7. Lunar points — [x] done ([docs](ocaml/docs/ephemeris.md))
Mean node and apogee = the secular part of module 6 (derived, not copied). True node and apogee
= the osculating elements of the Moon's state (lift `attic/formal/Principles/LunarAxes`).

### 7b. Observation — [x] done ([docs](ocaml/docs/observe.md))
Topocentric places (parallax, diurnal aberration, WGS84 observer, UT1 for rotation and TT for
bodies), horizontal coordinates and hour angle, phase, separation, disks, horizon altitudes:
the foundation of rise/set, eclipses and phases (module 11). Exam: Horizons observer tables.

### 8. Zodiac · 9. Houses · 10. Aspects — [x] done ([zodiac](ocaml/docs/zodiac.md), [houses](ocaml/docs/houses.md), [aspects](ocaml/docs/aspects.md))
Pure spherical geometry and combinatorics. Closed forms; proven iteration bounds where needed
(Placidus, Koch); polar behaviour specified. Exam: ERFA angles and main's fixtures.

### 11. Events — [x] done ([docs](ocaml/docs/events.md))
Crossings with the proven skip-interval enclosure (lift `Principles/Skip`, `Chord`,
`Longitude`); stations = zeros of x·ẏ − y·ẋ; seasons, ingresses, phases, aspect times,
void-of-course, transit passes, eclipses from the D-forms. Beat: `findStationPoints.180days`.
- [x] A: stations, ingresses, lunar phases, `getMoonPhase`, seasons, aspect times, void of course
  (`celestine/events`). Exam: USNO and Horizons. Every row beats main, and every search is faster.
- [x] B: rise, set, culminations, twilights (`findRiseSet`, `findCulminations`; new, main has
  none). Exam: Horizons (0.43 s) and USNO (minute rounding).
- [x] C: eclipses, global and local, in the NASA Canon's definitions. Exam: NASA catalogue and
  century counts, the Canon applied to Horizons; every row beats main.
- [x] D: ascendant signs, signs during, transit passes, local-day bounds. `searchTransitPasses`
  and `chartToNatalPoints` move to module 12 (they read charts and the transit orbs).

### 12. Chart, transits, progressions, retrograde progress — [x] done ([docs](ocaml/docs/chart.md))
Composition only. Beat: `calculateChart`.
- [x] `celestine/chart`: one TT, one frame (mean or true equinox throughout), sect from the Sun's
  altitude, lots, IANA zones. Exam: 40 Horizons charts 1800–2024 (whole chain from UT); every row
  beats main or lies within module 5's accuracy. 0.40× main.
- [x] `celestine/transits` (with main's `celestine/retrograde`): snapshots, orb passes (one certified
  sweep per body for all natal points, aspects and orb edges; 0.11× main), house ingresses,
  retrograde periods with shadows (Horizons), progress, next exact hit, `chartToNatalPoints`.
- [x] `celestine/progressions`: secondary, tertiary, minor, solar arc; year and month derived from
  module 4; lifted arcs; angles by solar arc (longitude, RA) or Naibod; progressed and directed
  events as certified events of the progressed sky. 0.48× main.

### 13. Package and cutover
Subpaths, `.d.ts`, a compatibility layer for the AGENTS.md consumer contract, then main's
`npm run check` against the new build.
- [x] One package entry, the root (Fox, 2026-12-14: "the root import should be the general purpose
  do it all variant, which can be tree shaken later on consumer's bundlers"). `node ocaml/js/build.mjs
  --package <dir>` writes:
  - `dist/index.js`: an ES module graph (Rollup `preserveModules`, one file per module, the
    engine under `dist/lib/`). With `sideEffects: false`, a bundler keeps only the modules behind
    the names imported.
  - `dist/index.cjs`: one CommonJS bundle.
  - `dist/<module>.d.ts/.d.cts`: the declarations.

  The root (`ocaml/js/src/index.mjs`, generated by `ocaml/js/gen-root.mjs`) exports the nine
  modules as namespaces and all 266 functions, constants and types by name. `Planet` is
  ephemeris's (all bodies); zodiac's dignity planets are a string union of the same values.
  The `celestine/<module>` subpaths, `celestine/precise` and `celestine/retrograde` are gone.
- [x] Consumer contract: ESM and CJS (`ocaml/js/test/package.test.mjs`, the successor of main's
  consumer gate) cover:
  - the root namespaces `time`, `zodiac`, `ephemeris`, `transits`, `aspects`, `chart`;
  - `ephemeris.CelestialBody`, `getNorthNode`, `getMeanLilith`;
  - `transits.findStationPoints` and `estimateNextAspect` (now an exact search);
  - main's aspect functions and enum values, and `calculateChart`'s fields.

  TypeScript resolves the types for ESM and CJS consumers.
- [x] Sizes, each import through the root (gzip-9, esbuild minified, as main's size gate;
  2026-12-16). Main's side includes `celestine/precise` wherever the import needs positions (the
  size baseline, Fox 2026-12-14), and `celestine/events` for everything:

  | Import | ours | main | ratio |
  |---|---:|---:|---:|
  | everything | 116.8 KB | 94.8 KB | 1.23 |
  | `toJulianDate` | 0.3 KB | 0.4 KB | 0.78 |
  | `eclipticToZodiac` | 0.6 KB | 0.7 KB | 0.91 |
  | `getMercuryPosition` | 10.6 KB | 4.2 KB | 2.52 |
  | `getSunPosition` | 9.1 KB | 2.8 KB | 3.26 |
  | `getAllPositions` | 67.6 KB | 48.7 KB | 1.39 |
  | `calculateChart` | 84.8 KB | 60.7 KB | 1.40 |
  | main's "realistic" consumer | 101.5 KB | 76.3 KB | 1.33 |
  | `events` namespace | 87.6 KB | 60.1 KB | 1.46 |
  | `searchTransits` | 75.6 KB | 51.4 KB | 1.47 |
  | `calculateProgression` | 80.7 KB | 53.5 KB | 1.51 |
  | `findSeasons` | 13.7 KB | 4.4 KB | 3.11 |

  Each `getXPosition` and `findSeasons` reference only their own body's series (and Earth's), so a
  single body is about 10 KB instead of the whole model (43 KB before 2026-12-16). Against main's
  truncated VSOP87 single-body series they are still 2.5–3.2×; the budget is per whole module
  (AGENTS.md). Everything that needs several bodies carries the whole derived model.
- [x] Cutover on `ocaml-rewrite` (2026-12-16), waiting for Fox's approval tags:
  - `package.json`: exports `.` and `./package.json` only; `build` becomes
    `node ocaml/js/build.mjs --package .`.
  - Delete main's TypeScript `src/` with its tests. The OCaml exams and the JS tests replace
    them.
  - Replace main's guards, which assume the TypeScript sources, the subpaths and main's API:
    - `consumer`: the package test;
    - `size`: root-import entries;
    - `api`: a new snapshot;
    - `perf`: re-based;
    - `coverage`, and `tsconfig`/`biome` includes.

    This needs `[guardrails-change-approved]`, `[api-change-approved]` and
    `[budget-increase-approved]`, each with Fox's quote.
  - CHANGELOG under a minor version, 0.10.0 (Fox, 2026-12-14: "the cutover will be a MINOR bump
    since were below 1.0 still").

  Done:
  - Main's last release is the devDependency `celestine-main` (`npm:celestine@0.9.0`); the bench,
    the JS tests and `scripts/rewrite` compare against it, never against a build of `src/`.
  - Main's fixtures live in `ocaml/test/fixtures/` (moved, byte-identical). Main's tolerances are
    `ocaml/js/test/reference.test.mjs` against the public API, with Horizons' IAU 1976/1980 frame
    moved into ours first (`ocaml/js/test/frame.mjs`). The mean node against ERFA faom03 is held to
    its measured 0.29″ in our frame (main 0.19″, Simon's own formula): below an arcsecond a mean
    node is a convention (`ocaml/docs/frames.md`, "Mean arguments").
  - The precision gate is the OCaml exam reading `budgets.json` (`check:precision`), every fixture
    row; the budgets are 1.25 × the measured maxima, never above main's.
  - Guards: the ratchet protects `ocaml/test/ephemeris/`, `reference.test.mjs` and
    `ocaml/test/fixtures/`; coverage counts the package graph; Biome lints `ocaml/js` and
    `examples`; tsc checks the declarations and the examples.
  - CI (`.github/actions/toolchain`: Lean, OCaml + Melange, Node): `npm run check` on every change,
    the package's tests on Node 20/22/24, the full exams and the byte-for-byte regeneration when
    their inputs change. Docs and publish use the same toolchain.
  - Events refine to 1e-8 day (was 1e-6): the phase angle at the instant is within main's 1e-3″.

### 14. Self-contained spec: our proofs on the laws of the reals, no Mathlib — [x] done

Fox, 2026-12-16: "we should only need to prove OUR parts in math here, not the foundation of
mathematics we build on". The spec imported all of Mathlib (≈ 7,400 modules, 7.2 GB) for real
numbers, sin/cos, derivatives and tactics; a lost cache once cost an hour on every core.

**Design.** `formal/Spec/Reals.lean`: the class `Reals R` states the facts of real analysis the
spec uses: ordered field (Lean's `Grind.Field`, `Grind.OrderedRing`, char 0), floor, sqrt, π
(3 < π < 3.15), sin/cos (addition formulas, Pythagoras, positivity on (0, π), Taylor remainder
bounds), `arg` (atan2), arcsin, arctan, exp, real powers, derivatives (sum, product, inverse,
chain, and each function's derivative), the mean value theorem and the intermediate value theorem:
11 operations, 48 laws. A toolkit of 42 lemmas is proved from them (abs, fract, cast order, floor
uniqueness, slope bounds, strict monotonicity, `V3` vectors with dot and cross). Every spec
theorem is proved for any `R` with those laws, in plain Lean 4 (`grind` does ring, field and linear
reasoning; nonlinear steps are explicit products of nonnegatives). Theorems depend on Lean's three
standard axioms only.

**Result (2026-12-16).**
- `lake build` from clean: 7.8 s wall, no dependencies (was: a 7.2 GB prebuilt Mathlib to fetch first).
- 19 spec files, 3,624 lines (was 4,078) plus `Reals.lean` (302).
- Trimmed: restatements of laws, near-duplicates and statements the engine does not use (the
  value-only chord screen, the old forward calendar kernel, plain Placidus iteration, …) are gone;
  several hypotheses that only served Mathlib's API are dropped (`reach_stable` for all `s`,
  `ang_mom_kepler` for `n ≠ 0`, `enter_stable` for all `g`).
- Strengthened where the trim met a dangling citation: `Spec.Orbit.kepler_eq` (unique solution),
  `newton_step` (quadratic convergence bound), `state` (position, velocity as the time derivative,
  vis-viva), `basis` (orthonormal frame), `elements_of_state`; `Spec.Moon.eccentricity_rate` (full
  ė); `Spec.Frames.combination` (the runtime's multi-argument sin/cos by rotation and complex
  products); the FastTrig bounds are tighter (|r|¹³/13!, |r|¹⁴/14!).
- The gate forbids `import Mathlib` and `native_decide` under `formal/Spec`, and every
  `Spec.<Module>.<name>` cited in the engine, tests, JS and docs must name a Lean declaration
  (21 stale citations found and fixed on the way).

## Decisions (Fox, 2026-12-12)

- **Size baseline (Fox, 2026-12-14: "Yes, that baseline"):** the ephemeris, and the package root
  that contains it, are measured against main's ephemeris plus its `celestine/precise` small
  bodies, which the rewrite includes at better accuracy. The 2× rule applies to that baseline.

- **D1/D2 (superseded):** Pluto and the five small bodies are ordinary bodies of the module 3
  model. No separate theory, no fit.
- **D3 ΔT (confirmed by Fox, 2026-12-12):** physics part derived (tides via lunar ṅ, J̇₂). The
  core–mantle residual is a measured input: SMH 2016 Table S15 (1000–1660.5) plus USNO.
  Exam to add in module 6: the original eclipse timings (SMH Tables S01–S14) predicted with the
  engine's own Moon.
- **D4 Domain:** 1000–3000 CE for all claims and bounds.
- **A1 open:** may the build ship generator-derived constants (deterministic from inputs,
  never hand-edited, counted in size), or must everything beyond the inputs be computed at
  runtime? Ask before module 5's D.

## Tricks catalogue

Record each trick once it is backed by a Lean theorem: source, theorem, module, measured gain.

| Trick | Source | Lean | Used in | Gain |
|---|---|---|---|---|
| sin/cos multiples by rotation | classical | `Spec.Numerics.sinCosMul_eq` | numerics | 0.77× vs per-term Math.sin (16 multiples) |
| exact-remainder angle reduction | IEEE fmod exactness | `Spec.Numerics.normDeg_of_rem` | numerics | 0.80× |
| retrograde = sign(x·ẏ − y·ẋ) | d/dt atan2(y,x) = (xẏ−yẋ)/(x²+y²) | todo | 5, 11 | removes 2 of main's 3 evaluations |
| one Kepler solve per body: the slow elements' drift by exact partials | implicit differentiation of Kepler's equation | `Spec.Orbit.kepler_partials` | 5–7 | every planet 7–10% faster; velocity exact |
| Halley steps by rotation: (sin F, cos F) carried through the steps, D = F − λ tracked | Halley; attic `Solver`, `Rotor` | `Spec.Orbit.residual`, `kepler_eq` | 5–7 | 2 sincos per solve instead of 6; planets 2–5% faster; 1.3e-14 rad vs converged Newton |
| JS without bounds-check helpers: Melange `-unsafe`, array literals for fixed sizes, compact argument table | Melange codegen (`Caml_array.get`/`make`) | — (native build keeps checks) | 5–11 | Sun ≈ 0.57×, Moon ≈ 0.75× per call (A/B in one process) |
| float arrays via `Array.create_float` or literals, never `Array.make` | V8 allocation-site feedback: Melange's one `Caml_array.make` learns generic elements from any record-valued caller, after which every float table it makes boxes its doubles | — | all | getMoonPhase after event searches 16.5 → 11.1 µs |
| one term list shared by ρ, ℓ, β (each argument product once) | — | `Spec.Frames.combination` | 5–7, 11 | series evaluation 0.80× (Moon), 0.85× (Earth); results identical to 1e-16 |
| all levels of a body in one crossings sweep; passes from crossing directions | kernel's sorted targets | `Spec.Search.safe_step`, `Spec.Transits.band_after_crossing` | 12 | year of transits 0.11 s (main 6.2 s); 0.11× on passes |
| progressed events = events of the progressed sky mapped by an affine time | — | `Spec.Progressions.progressed_inverse`, `progressed_deriv` | 12 | exact events where main estimated by mean motion |
| directions as crossings of the progressed Sun with synthetic levels | — | `Spec.Progressions.solar_arc_level` | 12 | all directed pairs in one sweep |

## Behaviour changes to confirm with Fox at cutover (module 13)

- Ephemeris: `getAllPositions` returns a plain object keyed by body name, in the order asked, typed
  by the bodies passed. Main returned a Map, with `getAllPositionsObject` as a second form, which
  is gone (Fox, 2026-12-16: "fold them in").
- Aspects: applying/separating is the sign of the instantaneous separation rate. Main compares
  now with one day later, which mislabels aspects that perfect within the day: about 10% of
  flags for fast bodies.
- Zodiac/aspects: exact normalisation (main's `((x % 360) + 360) % 360` mis-signs values within
  5e-13° of a boundary, and its snap of [360 − 1e-4, 360) to 0 is gone). Pattern bodies keep
  construction order. Unknown aspect type names are skipped (main throws).
- Houses: no cardinal snapping and fully converged Placidus. Main differs by up to 8.8e-4°.
- Sidereal time: IAU 2006-consistent GMST derived from the model (main: IAU 1982 formula; about
  0.1″ apart at present).
- Ephemeris frame of date: the precession derived from the model (≈ IAU 2006). Main's VSOP87D
  and its Horizons fixtures use IAU 1976 precession and the IAU 1980 obliquity, whose
  general-precession rate is ≈ 0.30″/century faster: ecliptic longitudes differ by ≈ 0.3″ × |T|
  (0.6″ in 1800, 3″ in 1000 CE). The exam undoes the fixtures' documented IAU 1976 rotation.
- Ephemeris span: NaN outside 1000–3000 CE (Sun, planets, Pluto, Moon) and 1800–2200 CE (Chiron,
  Ceres, Pallas, Juno, Vesta: main's `celestine/precise` span, where every one now beats main's
  precise Chebyshev model, 2026-12-14; they were 1600–2500 at 1–50′ before, and main's default
  Kepler orbits are degrees off). Main evaluates its truncated theories at any date. Light time and
  aberration are always applied (as in main, whose `includeAberration`/`includeLightTime`
  options are ignored); those two options are dropped.

- Ephemeris API (DX: one convention, Julian Dates TT, degrees, AU, one function per concept;
  Fox 2026-12-13: breaking changes are approved where they make the library better):
  - `getHeliocentricPosition(body, jd, { frame })` replaces the 42 `xHeliocentric{Longitude,
    Latitude,Distance}` functions (main mixed τ in millennia and Julian Dates, radians and degrees,
    unnormalised VSOP sums); `'Earth'` is accepted.
  - `getOrbitalElements(body, jd)` (one shape, this model's mean elements) replaces the 15
    `X_ORBITAL_ELEMENTS` constant objects with differing keys.
  - `getLunarArguments(jd)` replaces the 11 Moon helpers and the 8 Sun helpers in T with raw
    angles; the Sun's quantities come from `getSunPosition` and `getOrbitalElements('Earth')`.
  - `keplerAnomalies(meanAnomaly, eccentricity)` replaces `solveKepler`, `eccentricToTrue`,
    `meanToTrue`, `radiusVector` (whose argument orders differed).
  - `getSupportedRange(body)` replaces `MIN/MAX_JULIAN_DATE` (main's test span, not a model
    span); unit constants (`DEG_TO_RAD`, …) leave the ephemeris.
  - Lunar points: `getMeanNode`, `getTrueNode`, `getMeanLilith`, `getTrueLilith` only. Main's
    `getNorthNode` returned the true node while `Planet.NorthNode` is the mean node; it and the
    `*Longitude` getters (a field of the result) are dropped, as are the `*_CHARACTERISTICS`
    constants.
  - `getSign` / `getDegreeInSign` live in `celestine/zodiac`; the lots move to the chart
    (module 12), where the ascendant is.

- Observation inputs are TT Julian Dates, as everywhere else. The Earth's rotation uses UT1 =
  TT − ΔT internally.
- Events API (`celestine/events`):
  - one frame option, `includeNutation` (the deprecated `nutation` alias is gone);
  - one name per lunar phase (the short aliases `'new'`, `'full'`, … are gone);
  - `getMoonPhase(jd, observer?)` gains the topocentric variant;
  - `findStations` covers the four asteroids and throws for bodies without stations;
  - windows outside a body's modelled span throw instead of returning events from extrapolated
    theories;
  - `increasing` is defined at 0° and 180° (main: always false there).
  - rise, set, culmination and twilight searches are new (`findRiseSet`, `findCulminations`);
  - `findAscendantSigns(startJD, endJD, observer, opts)` takes an observer object; with
    `includeNutation` it uses apparent sidereal time and the true obliquity (main shifted a
    mean-frame ascendant by Δψ);
  - `findTransitPasses` returns `{ enterJD, leaveJD, exact: [{ jd, jdUT }], durationDays,
    retrograde, clipped }` (no calendar strings); `localDayToUT` becomes `localDayBounds`, which
    returns TT bounds for the searches as well as UT;
  - eclipse events from `findEclipses` are taken as they are by the local functions (no second
    search); a Julian Date still resolves to the nearest eclipse.

- Chart API (`celestine/chart`): `calculateChart(birth, options)` keeps the contract fields
  (`planets[].name/signName/degree/formatted/isRetrograde`, `angles.ascendant.*`, nodes outside
  `planets[]`) and otherwise is new: `bodies`/`points` lists replace the include flags; points are
  named as in `celestine/ephemeris` (`TrueNorthNode`, `Lilith`); `timezone` also takes an IANA
  zone; one frame (`includeNutation`) for bodies, sidereal time and obliquity (main mixed mean
  angles with TT bodies and UT `calculated`); `isDaytime` is the Sun's altitude (main: ecliptic
  arc, wrong inside the polar circles); aspects include the ascendant and midheaven and leave out
  the south nodes; `aspects` is the plain array (main: `{ all, byBody, byType, count, summary }`);
  `warnings` are returned (main dropped them); lots carry no formula string;
  `calculateChartAt(jd, place)` takes TT. Dropped helpers: `formatChart`, filters, group-bys.
- Transits API (`celestine/transits`): `getTransits` (snapshot; phase applying/separating from the
  deviation's rate, main's rule was wrong for every aspect but the conjunction),
  `searchTransits` (passes with every exact hit; main's legacy search never found conjunctions or
  oppositions and duplicated entries), `findHouseIngresses`, `findRetrogradePeriods` (stations and
  shadow in one object), `getRetrogradeProgress` (moved from `celestine/retrograde`; `progress` in
  [0, 1]), `findNextTransit` (a search, replacing the one-call estimate `estimateNextAspect`).
  `findStationPoints` and `estimateNextAspect` are the compatibility layer's (module 13).
- Progressions API (`celestine/progressions`): `calculateProgression(natalChart, jd, options)` and
  `findProgressionEvents(natalChart, startJD, endJD, options)` replace main's ~70 helpers. Year
  365.242192 d (main 365.25), tertiary rate one tropical month per day (main 12), angles by a
  correct sidereal time (main passed the JD as GMST), arcs lifted exactly, ΔT applied (main none).
- Package (module 13): one entry, the root, an ES module graph that bundlers shake; the
  `celestine/<module>` subpaths (with `precise` and `retrograde`) are gone, the modules are
  namespaces of the root and every name is also exported flat.
- Consistency pass (2026-12-14):
  - Horizons: one vocabulary, `'standard' | 'civil' | 'nautical' | 'astronomical' | number`, for
    `horizonAltitude` and `findRiseSet` (ephemeris had `'sunrise' | 'moonrise'`, which were the
    same).
  - time: `julianDate` and `calendarDate` (duplicates of `toJulianDate` and `fromJulianDate`) are
    gone; `toJulianDate` defaults hour, minute and second to 0. `meanObliquity(jd)` (TT Julian
    Date) sits next to `trueObliquity(jd)`; houses' `meanObliquity(T)` and
    `obliquityOfEcliptic(jd)` are gone.
  - `findTransitPasses` takes orbs in (0°, 90°).
  - `localDayBounds` reads its date in the library's calendar (Julian before 1582-10-15), as
    `toJulianDate` does; it used the proleptic Gregorian calendar. Civil dates are validated in
    that calendar (1500-02-30 and the reform's skipped days throw).
  - Errors: TypeError for a value of the wrong kind, RangeError for one out of its domain,
    everywhere (zodiac and houses threw plain Errors).
  - Type names are unique across modules: `StationEvent` (events), `LongitudePass`
    (`findTransitPasses`), `RetrogradeStation` (transits), `ChartDignity` (chart); a progressed
    station event has `type`, as the events' stations.
- Search kernel (module 11): every step is at least the forced minimum `tol`. Before, a step
  bounded by two levels a few ulps apart could underflow the spacing of Julian Dates and hang.

## Evaluated and rejected (2026-12-14 audit of the previous attempt and the candidates)

The previous attempt (`attic/`, tag `rewrite-snapshot-2026-12-12`) is removed from the tree. Each
idea was checked against the current code; lifted ones are cited by file in formal/Spec.
- Query-time integration with step certificates (attic `Principles/Skip`, `Step*`, `Drift*`,
  `Envelope`, …): 160–185 ms per cold query in Node (attic `bench/propagation`) against ≈ 1 µs
  for the derived series. No consumer for those certificates.
- Certificates and packing for fitted tables (`GridCertificate`, `Packed`, `PhaseGrid`, …): the
  tables are gone. Packing measured −349 B gz on Pluto for +42% first-call time.
- Relativistic aberration as a Lorentz boost: (v/c)² ≈ 0.002″, below the model error.
- ODE well-posedness proofs for the oracle: no speed, size or accuracy gain.
- Laplace coefficients by recurrence: the generator takes perturbations by FFT of Gauss rates;
  no runtime use.
- Minimax atan2, Estrin evaluation: 2–3 atan2 and degree 4–12 polynomials per position, under 2%
  of a call; not worth a Remez bound in Lean.
- Old ΔT tables and their float proofs: ΔT is physics plus SMH 2016 and USNO now.
- Segmented base orbits for the small bodies (2026-12-14): each mean element as a cubic B-spline
  with knots every 4 or 10 years, the series refitted on top. Ceres reached 61″ and 114″, against
  4.6″ for the global mean orbit with the same target: the series' arguments come from the global
  mean motions, and a base that follows the slow wander moves the residual off those lines. What
  closed the gap was more identification rounds and a tighter target (see ephemeris.md).

## Parked (do not work on these during a rung)

- Lense–Thirring and other effects below the model error that O measures.
  Add them only when the exam shows they are needed.
- Certificates for fitted tables (`attic/formal/Celestine/GridCertificate`, `Packed`, …).
- Floating-point refinement proofs of OCaml/Melange as a whole.
- Observer events (rise/set/twilight), close approaches, occultations, IANA zoneinfo: after 13.
