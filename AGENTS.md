# Working on Celestine

## Mission

The best astrology and astronomy engine: MIT, zero runtime dependencies, identical results in browser
and server. Order: correctness, then CPU, memory, bundle size. Large coefficient tables slow page
loads. Every public claim (README, npm, docs) is backed by a test, fixture or committed measurement
script.

## How the engine is built — read this first

Since 0.10.0 the library is a bottom-up, first-principles engine: **Lean spec → OCaml → Melange JS**.
The TypeScript library of 0.9.0 and earlier lives only in git history (tag `v0.9.0`).

### Every module climbs four stages

The engine is built from physics, not from other people's tables. Each module goes through four stages,
in this order. A stage is done only when the previous one is.

1. **Physics (P): the governing equations and their irreducible inputs.** `formal/Spec/<Module>.lean`
   states the equations (Newtonian N-body + leading relativity, rigid/elastic Earth rotation, torque
   on an oblate Earth, spherical geometry, ...), units, domain and boundary cases. The only numbers
   allowed are *irreducible inputs* in `ocaml/lib/inputs/<module>.ml`, each with its source and
   uncertainty. An input is irreducible only if no equation in the model can produce it: physical
   constants (GM, c, J2, Love numbers), the initial state at one epoch, and measured records of
   processes the model cannot predict (e.g. the decade-scale core-mantle part of Earth's rotation).
   Everything else is *derived*.
2. **Oracle (O): solve the physics faithfully, however slowly.** A test-only OCaml solver in
   `ocaml/oracle/` (e.g. high-order Taylor or Störmer integration from the epoch state). Lean
   proves the integrator's ingredients (force law, recurrences, remainder bounds); conservation laws
   (energy, angular momentum) are checked numerically. The oracle against the reference observations
   measures the **model error**. The oracle never ships.
3. **Derivation (D): transform the solution into a form you can evaluate cheaply at any date.**
   Closed forms, perturbation series in the fundamental arguments, secular theory, frequency
   decomposition of the oracle solution, reference-frame identities. Each transformation is a Lean
   theorem (identity or error bound) or a certified numerical bound against the oracle. If the cheap
   form needs derived constants, a committed generator in `ocaml/gen/` computes them from the inputs.
   Derived files are never hand-edited; `npm run regen` re-derives the committed ones and
   compares them byte for byte (`-- --write` accepts). The fast form is compared against the
   **oracle**, not against observations. That separates implementation error from model error.
4. **Fast (F): implement D with every proven trick.** `ocaml/lib/<module>.ml`, with each function citing
   its Lean name. Count transcendental calls per query and drive the count down: sin/cos once per
   fundamental argument and the rest by rotation recurrence and angle addition; analytic velocities
   (never finite differences); the retrograde flag from the sign of the cross product
   `x·ẏ − y·ẋ`, which is exact with no atan derivative; Horner/Estrin; non-iterative Kepler starters;
   minimax replacements for `atan2`/`asin` with proven bounds; no `Math.hypot`; no allocation in
   hot paths. Then the Melange JS with a thin binding and `.d.ts` in `ocaml/js/`.

The **exam** comes last: native and JS tests run the complete reference sets (JPL Horizons, USNO,
IERS/ERFA, NASA catalogues) from `ocaml/test/fixtures/` and check that
error ≤ model error (O vs reference) + proven/certified D and F bounds. Retrograde flags and event
directions must match on every reference point.

Start correct, then get fast. A first F that is slow but proven is progress. A fast F with no derivation
behind it is not.

What is proven and what is not: the Lean spec proves the formulas and algorithms and their
properties (identities, error bounds, convergence, search step bounds) for any type satisfying the
laws of the reals in `formal/Spec/Reals.lean`. The floating-point OCaml and JS are tested against
those bounds and the references, not proven; floating-point refinement proofs are not done.
Public text must not claim more.

### What may ship in the runtime

- **Irreducible inputs** (stage P), each with source and uncertainty, in `ocaml/lib/inputs/`.
- **Derived constants** produced by a generator from those inputs (stage D), counted in
  the package size. Over time, move derivations into the runtime wherever computing them is cheaper
  than shipping them.
- **Forbidden:** any number chosen or adjusted to match reference data; fitted coefficients;
  copied third-party theory tables used as a shortcut around the derivation (VSOP87, ELP and IAU
  series are *checks* for our derived series, not inputs); interpolation grids or surrogates;
  memoization across calls; date-specific corrections; warm state. Sharing work *within one call*
  (one Earth state for ten bodies) is fine.
- **Reference data** lives only under `ocaml/test/`, is fetched by committed scripts, and is never
  imported by `ocaml/lib/` or the generators.
- If something seems impossible to derive, write down why in the module doc (which equation is
  missing which state) and ask Fox. Never paper over it with a fit.

### The three targets, all at once

- **Speed:** measured cold-per-call: varying inputs per call, no cross-call state. "Warm vs cold"
  is not an excuse. At the cutover the JS beat 0.9.0's TypeScript on every comparable workload;
  keep it that way.
- **Accuracy:** as good as the speed budget allows; every claimed error comes from the Lean bound
  plus the measurement over the full reference set, never from a hand-picked sample.
- **Size:** as small as possible. Some growth for hand-crafted fast code is acceptable; growth
  from data tables is not. Derived constants must earn their bytes against computing them at runtime.

### Discipline

- One thing at a time. Ideas outside the task go to an issue, not into code.
- No coefficient tweaking. If the exam misses the bound, the physics (P) or a derivation (D) is
  wrong: find which by comparing O and F against each other and the reference, then fix the
  equation or the proof, not the numbers.
- Never choose a model, truncation or constant by looking at reference residuals. Reference data
  is the final exam, not training data.
- Docs: one short `ocaml/docs/<module>.md` per module (formulas → Lean names → measured table).
  Measurements come from committed tests or scripts, with date and machine. No narrative
  measurement reports, no one-off audit/bench/profile scripts left behind.
- Don't optimize cold paths (validation messages, formatting). Optimize the hot math.
- The previous rewrite attempt lives only in git history (tag `rewrite-snapshot-2026-12-12`,
  directory `attic/`). Its ideas were evaluated on 2026-12-14: what was useful is lifted (cited by
  file in formal/Spec), the rest (query-time integration, fitted-table certificates) was rejected
  with measurements.
- Look for known tricks before inventing: search the literature (Fukushima, Laskar's frequency
  analysis, Markley's Kepler solver, Laplace-coefficient recurrences, Brown/Hill lunar theory,
  Kinoshita nutation) and record each one in the module doc with its source and the Lean theorem
  that admits it.
- Packaging stays simple: one entry, the root `celestine`, the general-purpose do-it-all import
  (Fox, 2026-12-14: "the root import should be the general purpose do it all variant, which can be
  tree shaken later on consumer's bundlers"). See *Packaging* below. No subpaths, no hand-made
  chunking, no tricks to make size numbers look better (Fox, 2026-12-12: "DO NOT cheat or
  complicate again by this sub sub import stuffs"). Shrink size through the math and data, not the
  packaging, and never trade accuracy or speed for bytes (Fox, 2026-12-13).
- Breaking API changes are welcome when they make the library clearer or safer. The production
  consumer contract below is preserved by a thin compatibility layer.
- The public API is defined by `ocaml/js/src/*.d.ts` and the generated root
  `ocaml/js/src/index.d.ts` (`ocaml/js/gen-root.mjs`). Never document a name that is not there.

## Toolchain and commands

Node ≥ 20 (`.nvmrc` selects 22); OCaml ≥ 5.3, dune ≥ 3.23 and Melange ≥ 6 from opam
(`celestine.opam`, `celestine-js.opam`; CI uses `.github/actions/toolchain`); Lean v4.24.0 through elan
(`formal/lean-toolchain`, no dependencies, seconds from clean).

| Command | What |
|---|---|
| `npm run check` | everything below except the exam and regen: the definition of green, run by CI |
| `npm run check:spec` | Lean spec: builds, no sorry/axiom/admit, no Mathlib, every cited `Spec.*` name exists |
| `npm run test:engine` | `dune build @default @runtest`: native build and tests (accuracy against every fixture row) |
| `npm run test:exam` | `dune build @exam`: full-density certificates and the oracle's model error |
| `npm run build` | `node ocaml/js/build.mjs --package .`: Melange build, then `dist/` (ES module graph, CJS bundle, types) |
| `npm test` | JS tests (`ocaml/js/test/*.test.mjs`) against `dist/` |
| `npm run regen` | re-derive the committed generated data and compare byte for byte (≈ 25 min; `-- --write` accepts) |

Run `npm run test:exam` after engine changes and `npm run regen` after generator or input changes.

## Never

- Never loosen a test tolerance to get green. Fix the code or stop and report the measurement.
- Never edit reference fixtures (`ocaml/test/fixtures/`) by hand; they come from the committed
  fetch scripts (`scripts/fixtures/`, `scripts/horizons/`, `scripts/events/`, …).
- Never trade one of correctness, speed and size for another without Fox's yes.
- Never silently change time or frame semantics. Ephemeris and event JD input is TT;
  `calculateChart` takes civil time and applies ΔT. The default frame is mean ecliptic/equinox of
  date; `includeNutation: true` selects the true equinox.
- Never commit generated dist, docs output or coverage.

## Releases

Fox, 2026-10-24: "Standing rule: push to main and release 0.x versions after green CI without
asking; 1.x and breaking changes need my yes."

Fox: "ensure to do MEANINGFUL chunks of work instead of inflating version numbers with one tiny
thing at a time"

So: batch user-visible work into meaningful 0.x releases, aim for at most one release per week
unless a consumer is broken, and release only after green CI. 1.x and behaviour or breaking
changes need Fox's yes. Every user-visible change gets a CHANGELOG (Keep a Changelog) entry under
`[Unreleased]`; output shifts get their own "Changed (output shift)" section with numbers.

npm: `npm run release:minor` (or `:patch`, `:major`) runs the check, bumps the version, pushes the
tag, and `.github/workflows/publish.yml` publishes with provenance and creates the GitHub release.
opam: after the GitHub release, open the opam-repository pull request for `celestine.opam` only
(`opam publish celestine.opam <tag archive>`, or by hand in a fork); never `celestine-js.opam`.
Both are generated from `dune-project`, edit that.

## Public API contract

A production consumer relies on the following exact names, signatures, fields, and string values.
Preserve bare-function calls and optional arguments. `ocaml/js/test/package.test.mjs` tests it.

- Root namespaces: `time`, `zodiac`, `ephemeris`, `transits`, `aspects`, `chart` (alongside
  `houses`, `events`, `progressions`); root `CelestialBody` also serves as a type. Keep
  `aspects.findPatterns` for type-checked legacy scripts.
- `time.toJulianDate({year,month,day,hour,minute,second,timezone?}): number` accepts hours >=24,
  including 84, without throwing; its output is UT JD. `time.fromJulianDate(jd)` returns
  `{year,month,day,hour,minute,second}`.
- `zodiac.eclipticToZodiac(longitude)` returns `sign`, `signName`, `longitude`, `degreeInSign`,
  `degree`, `minute`, `second`, `formatted`. Exact sign names are `Aries Taurus Gemini Cancer Leo
  Virgo Libra Scorpio Sagittarius Capricorn Aquarius Pisces`. Format is `D°MM'SS" Sign`.
- `ephemeris.getSunPosition`, `getMoonPosition`, `getMercuryPosition`, `getVenusPosition`,
  `getMarsPosition`, `getJupiterPosition`, `getSaturnPosition`, `getUranusPosition`,
  `getNeptunePosition`, `getPlutoPosition`, `getChironPosition`, `getCeresPosition`,
  `getPallasPosition`, `getJunoPosition`, `getVestaPosition`: each `(jd: number, options?) =>
  PlanetPosition`, callable with one argument as a bare reference. Preserve `longitude` in [0,360),
  `longitudeSpeed` in degrees/day (negative means retrograde), and `isRetrograde`.
- `ephemeris.getNorthNode(jd)` returns `northNode`, `southNode`, `speed`, `isRetrograde`;
  `getMeanLilith(jd)` returns `longitude`, `speed`, `isRetrograde`.
- `transits.findStationPoints(body: CelestialBody,startJD,endJD): StationPoint[]` preserves
  `type` values `'station-retrograde' | 'station-direct'`, `jd`, `longitude`.
  `transits.estimateNextAspect(body,natalLongitude,aspectAngle,fromJD): number | null`.
- `aspects.findAllAspects(bodies: {name,longitude,longitudeSpeed?}[],
  {aspectTypes?: AspectType[],orbs?: Partial<Record<AspectType,number>>}): Aspect[]`;
  `calculateAspects(bodies,config?)` returns `{aspects: Aspect[], …}`.
  `detectGrandTrine(aspects)`, `detectTSquare(aspects)`, `detectGrandCross(aspects)` return
  `AspectPattern[]`; `.bodies: string[]` must equal input name strings.
  `AspectType.Conjunction`, `Trine`, `Square`, `Opposition` have exact values
  `'conjunction'`, `'trine'`, `'square'`, `'opposition'`.
- `chart.calculateChart(birth: {year,month,day,hour,minute,second,timezone,latitude,longitude},
  {houseSystem: 'placidus'}): Chart`. Preserve `planets[].name` values `Sun`, `Moon`, `Mercury`,
  `Venus`, `Mars`, and `signName`, `degree`, `formatted`, `isRetrograde`. Preserve
  `angles.ascendant.signName`, `degree`, `formatted`. Keep nodes out of `planets[]`.
- `CelestialBody` string enum values: `'Sun' 'Moon' 'Mercury' 'Venus' 'Mars' 'Jupiter' 'Saturn'
  'Uranus' 'Neptune' 'Pluto'`.

Precision shifts near sign/house boundaries are allowed. Performance matters on client pages:
a production consumer expects a 180-day scan under 5 s and 10 snapshots under 500 ms.

## Repo map

- `formal/`: the Lean 4 spec. `Spec/Reals.lean` (the laws of the reals everything stands on) and
  one `Spec/<Module>.lean` per engine module. See `formal/README.md`.
- `ocaml/lib/`: the engine (F), one module per spec file, each function citing its Lean name;
  `ocaml/lib/inputs/` the irreducible inputs; `ocaml/lib/*_data.ml` the committed derived data.
- `ocaml/gen/`: the generators (D) and `ocaml/gen/inputs/` (measured records they use).
- `ocaml/oracle/`: the N-body oracle (O). Test-only, never shipped.
- `ocaml/test/`: native tests and exams per module; `ocaml/test/fixtures/` the reference data
  (Horizons, ERFA, USNO, NASA, ΔT, asteroids, …). Never shipped, never imported by `ocaml/lib/`.
- `ocaml/js/`: Melange bindings, `src/*.mjs` and `src/*.d.ts` (the public API), `gen-root.mjs`
  (the root `index`), `build.mjs` (the package), `test/` (JS tests, including the package and
  consumer contract).
- `ocaml/docs/`: one page per module: formulas, Lean names, measurements.
- `scripts/check-spec.mjs` (`npm run check:spec`), `scripts/regen.mjs` (`npm run regen`).
- `scripts/fixtures/`, `scripts/horizons/`, `scripts/events/`, `scripts/delta-t/`, `scripts/time/`:
  fixture fetchers.
- `scripts/bench/`: the accuracy page generator and the library comparison.
- `docs/GUIDE.md`, `docs/COMPARISON.md`, `doc/landing.md`: documentation sources for typedoc
  (`typedoc.json`); the generated site under `docs/` is not committed.

## Packaging

One entry, the root `celestine`. `node ocaml/js/build.mjs --package <dir>` writes:

- `dist/index.js`: an ES module graph (Rollup `preserveModules`, one file per module, the engine
  under `dist/lib/`). The package declares `sideEffects: false`, so a bundler keeps only the
  modules behind the imported names. Modules have no import-time effects beyond constants.
- `dist/index.cjs`: one CommonJS bundle.
- `dist/<module>.d.ts` and `.d.cts`: the declarations, copied from `ocaml/js/src/`.

The root exports the nine modules as namespaces and every function, constant and type by name.
`package.json` exports `.` and `./package.json` only. Ship readable JavaScript without
sourcemaps; maps to unshipped source are not useful.

`ocaml/js/test/package.test.mjs` tests the package as a consumer sees it: ESM and CJS
resolution and parity, bundling, and TypeScript consumers in both module systems.

The OCaml library is the opam package `celestine`: `ocaml/lib`, native only, no Melange. The
JavaScript build compiles the same sources with Melange as the dune package `celestine-js`
(`ocaml/js/lib`, copied sources, never published to opam; its libraries are named `celestine_js*`
because library names must differ, and two alias modules give the shared sources the names they
use). `ocaml/gen`, `ocaml/oracle` and the tests are private and never installed.
