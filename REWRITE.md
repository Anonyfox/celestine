# The rewrite: plan, ladder, status

Rules: [AGENTS.md → The rewrite](AGENTS.md#the-rewrite-branch-ocaml-rewrite--read-this-first).
This file is the single source of truth for *what is next*. Work on the first unticked rung only.
Tick a box only when `npm run rewrite:check` is green for it.

## Layout

```
formal/                 Lean 4 + mathlib (pinned). One file per module under formal/Spec/.
  Spec.lean             imports every Spec/*.lean; `lake build` must stay green.
ocaml/lib/              the engine. One .ml (+ .mli) per module, names mirror formal/Spec.
ocaml/test/             native tests; read fixtures straight from src/**/__fixtures__ and
                        ocaml/test/fixtures/ (dense reference grids). Never shipped.
ocaml/js/               melange.emit, thin bindings, hand-written .d.ts, JS tests, bench.
ocaml/docs/<module>.md  formulas → Lean names → generated measurement table. One page.
scripts/rewrite/        rewrite:check gate, cold-per-call bench vs main, size, fixture fetchers.
attic/                  previous attempt (tag rewrite-snapshot-2026-12-12). Read-only quarry.
src/                    main's TypeScript: untouched baseline + oracle until cutover.
```

## Definition of done for a rung

1. `formal/Spec/<M>.lean`: every shipped formula defined; the cheap runtime form proven equal
   to the textbook form; every approximation's error bound proven over the stated domain.
   No `sorry`/`axiom`. Short — if it sprawls, the decomposition is wrong.
2. `ocaml/lib/<m>.ml`: implements exactly the spec, each function cites its Lean name.
   No data beyond published-theory coefficients; nothing from `ocaml/test`.
3. Tests run the **whole** reference set for the module (native and JS) and assert:
   error ≤ proven bound + stated model error; retrograde flags / event directions exact.
4. Bench: JS median per call < main's TS median per call on every comparable workload,
   inputs varying per call, no cross-call state. Native timing recorded too.
5. Size: gzip-9 of each subpath entry recorded; no data-table growth.
6. `ocaml/docs/<m>.md` updated (generated table), REWRITE.md box ticked, one commit with the
   before/after numbers in the message.

## The ladder (bottom up)

Each rung lists what it ships, what it must beat, and what it is measured against.

### 0. Skeleton and gate
- [x] `formal/` lake project (Lean v4.24.0, mathlib v4.24.0), `Spec.lean` root builds.
- [x] `ocaml/lib` dune library `celestine`, `ocaml/test`, `ocaml/js` melange emit + esbuild
      bundle (ESM with shared chunks, CJS per entry); entries listed in `ocaml/js/entries.mjs`.
- [x] `scripts/rewrite/bench.mjs` + `workloads.mjs`: cold-per-call harness running main's built
      `dist/` and the rewrite's JS on identical varying inputs, interleaved, median ratio; exits
      1 if any ratio ≥ 1.
- [x] `scripts/rewrite/check.mjs` → `npm run rewrite:check`: no sorry/axiom/admit, engine lint
      (Spec citation, no test data, no Hashtbl/lazy/Atomic/top-level ref, >64 float literals
      need a `(* Published coefficients: <source> *)` header), lake build, dune build +
      runtest, JS build + tests, size table, bench vs main.

Dense reference grids are added per rung (DoD item 3): committed fetch scripts produce
uniform-step grids over the module's whole domain plus station/perihelion neighbourhoods,
stored under `ocaml/test/fixtures/`, never curated samples.

### 1. Numerics (`Spec/Numerics`) — [x] done ([docs](ocaml/docs/numerics.md))
Angle normalisation to [0,360) and (−180,180], deg/rad, Horner, Clenshaw/angle-addition
recurrence for sin(kx), cos(kx) from one sin/cos pair (equality + roundoff bound), atan2-based
longitude, unwrapping. Everything above builds on these. Bench: micro only, vs main helpers.

### 2. Time (`Spec/Time`)
Calendar ↔ JD (Julian/Gregorian switch, hours ≥ 24, timezone), Julian centuries, ΔT model,
UT ↔ TT and its inverse bound, GMST/GAST, LST, validation.
Beat: `time.toJulianDate.x64`, `fromJulianDate`, `deltaT`, `localSiderealTime`.
Reference: USNO ΔT, ERFA sidereal values. Lift from attic: `Celestine/Calendar`,
`Celestine/DeltaTInverse`, `Principles/AstroTime`.

### 3. Frames (`Spec/Frames`)
Obliquity, precession to mean of date (IAU 1976 like main), nutation (IAU 2000B truncated by
proven bound), ecliptic ↔ equatorial, annual aberration, light-time iteration count bound.
Reference: ERFA values (`src/ephemeris/__fixtures__/nutation-iau2000a.json`).

### 4. Sun (`Spec/Sun`)
Earth heliocentric VSOP87 truncated by proven bound, geocentric apparent Sun, **analytic**
longitude speed (differentiated series, with its own bound).
Beat: main `getSunPosition`. Reference: Horizons Sun grid.

### 5. Moon (`Spec/Moon`)
Published lunar theory (ELP/MPP02 or Meeus ELP-2000/82 subset), truncation bound, analytic speed.
Beat: `getMoonPosition` (179.6 µs budget baseline). Reference: Horizons Moon grid.

### 6. Planets (`Spec/Planets`)
Mercury–Neptune VSOP87 truncated per body by proven bound; one Earth per call; analytic speed;
retrograde flag provably correct wherever |speed| > speed bound (state the station band).
Beat: `getMercuryPosition`, `getAllPositions` (ten bodies). Reference: Horizons grids.

### 7. Pluto (`Spec/Pluto`) — needs decision D1.

### 8. Lunar points (`Spec/LunarPoints`)
Mean/true node, mean/true Lilith from published formulas; analytic speeds.

### 9. Small bodies (`Spec/SmallBodies`) — needs decision D2.

### 10. Zodiac (`Spec/Zodiac`)
Sign/degree decomposition, rounding rules of `formatted`, sign properties.

### 11. Houses (`Spec/Houses`)
Angles (ASC/MC/Vertex), Placidus, Koch, Campanus, Regiomontanus, Porphyry, Equal, Whole Sign;
closed forms where they exist, proven iteration bounds where not; polar behaviour specified.
Reference: ERFA angles fixture.

### 12. Aspects (`Spec/Aspects`)
Separation, orbs, applying/separating from speeds, patterns (grand trine, T-square, grand
cross, …) as pure combinatorics.

### 13. Events (`Spec/Events`)
Crossing search with the proven skip-interval enclosure (lift `Principles/Skip`, `Chord`,
`Longitude`), stations as roots of analytic speed, seasons, ingresses, lunar phases, aspect
times, void-of-course, transit passes, eclipses.
Beat: `transits.findStationPoints.180days`, events workloads. Reference: Horizons/USNO/NASA
event fixtures in `src/events/__fixtures__`.

### 14. Chart, transits, progressions, retrograde progress
Composition only; no new math without a spec. Beat: `calculateChart`.

### 15. Package and cutover
Subpath package, `.d.ts`, compatibility layer for the production consumer contract in
AGENTS.md, then main's full `npm run check` against the new build.

## Decisions needed from Fox

- **D1 Pluto.** No VSOP87 Pluto. Candidates: Chapront–Francou/Meeus periodic theory
  (1885–2099, published), or a published numerical theory. Range vs size.
- **D2 Chiron, Ceres, Pallas, Juno, Vesta.** No compact published analytic theory. Candidates:
  published osculating elements + Keplerian two-body (cheap, degrees off over centuries), or
  Keplerian + first-order secular/periodic perturbations from Jupiter/Saturn (formula-based,
  proven, more CPU), or drop the arcsecond claim. Fitting our own tables is ruled out.
- **D3 ΔT.** Earth rotation is observational by nature. Candidates: published piecewise
  polynomials (Espenak–Meeus 2006) or the published Stephenson–Morrison–Hohenkerk 2016 spline,
  verbatim. Main ships USNO observed knots.
- **D4 Domain.** Precision claims over 1800–2200 (planets) and 1900–2100 (Moon) like main, or
  wider at the cost of longer series.

## Parked (do not work on these during a rung)

- N-body / post-Newtonian / tidal / spin model (`attic/formal/Principles/*` beyond the lifts
  named above). Research, not product.
- Certificates for fitted tables (`attic/formal/Celestine/GridCertificate`, `Packed`, …).
- Floating-point refinement proofs of OCaml/Melange as a whole.
- Observer events (rise/set/twilight), close approaches, occultations, IANA zoneinfo: after 15.
