# Working on Celestine

## Mission

The best astrology and astronomy engine: MIT, zero runtime dependencies, identical results in browser
and server. Order: correctness, then CPU, memory, bundle size. Large coefficient tables slow page
loads. Every public claim (README, npm, docs) is backed by a test, fixture or committed measurement
script.

## How the engine is built — read this first

Since 0.10.0 the library is a bottom-up, first-principles engine: **Lean spec → OCaml → Melange JS**.
The TypeScript library of 0.9.0 and earlier lives only in git history (and in
`node_modules/celestine-main`, the `celestine@0.9.0` dev dependency used as the comparison
baseline). The plan, the module ladder, the decisions and the *Parked* list live in
[REWRITE.md](REWRITE.md); work only on what it names as next.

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
   Derived files are never hand-edited; `node scripts/rewrite/regen.mjs` re-derives the committed
   ones and compares them byte for byte (`--write` accepts). The fast form is compared against the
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
directions must match on every reference point. **Gate:** `npm run rewrite:check` (REWRITE.md).

Start correct, then get fast. A first F that is slow but proven is progress. A fast F with no derivation
behind it is not.

What is proven and what is not: the Lean spec proves the formulas and algorithms and their
properties (identities, error bounds, convergence, search step bounds) for any type satisfying the
laws of the reals in `formal/Spec/Reals.lean`. The floating-point OCaml and JS are tested against
those bounds and the references, not proven; floating-point refinement proofs are on the Parked
list. Public text must not claim more.

### What may ship in the runtime

- **Irreducible inputs** (stage P), each with source and uncertainty, in `ocaml/lib/inputs/`.
- **Derived constants** produced by a generator from those inputs (stage D), counted in
  the size budget. Over time, move derivations into the runtime wherever computing them is cheaper
  than shipping them.
- **Forbidden:** any number chosen or adjusted to match reference data; fitted coefficients;
  copied third-party theory tables used as a shortcut around the derivation (VSOP87, ELP and IAU
  series are *checks* for our derived series, not inputs); interpolation grids or surrogates;
  memoization across calls; date-specific corrections; warm state. Sharing work *within one call*
  (one Earth state for ten bodies) is fine.
- **Reference data** lives only under `ocaml/test/`, is fetched by committed scripts, and is never
  imported by `ocaml/lib/` or the generators.
- If something seems impossible to derive, write down why in REWRITE.md (which equation is missing
  which state) and ask Fox. Never paper over it with a fit.

### The three targets, all at once

- **Speed:** generated JS must beat 0.9.0's TypeScript (`celestine-main`) on every comparable
  workload, measured cold-per-call: varying inputs per call, no cross-call state. "Warm vs cold" is
  not an excuse.
- **Accuracy:** as good as the speed budget allows; every claimed error comes from the Lean bound
  plus the measurement over the full reference set, never from a hand-picked sample.
- **Size:** as small as possible. Some growth for hand-crafted fast code is acceptable; growth
  from data tables is not. Derived constants must earn their bytes against computing them at runtime.

### Discipline

- One rung at a time. Ideas outside the rung go to the *Parked* list in REWRITE.md, not into code.
- No coefficient tweaking. If the exam misses the bound, the physics (P) or a derivation (D) is
  wrong: find which by comparing O and F against each other and the reference, then fix the
  equation or the proof, not the numbers.
- Never choose a model, truncation or constant by looking at reference residuals. Reference data
  is the final exam, not training data.
- Docs: one short `ocaml/docs/<module>.md` per module (formulas → Lean names → measured table).
  Measurement tables are generated by `rewrite:check`, not written by hand. No narrative
  measurement reports, no one-off audit/bench/profile scripts left behind.
- Don't optimize cold paths (validation messages, formatting). Optimize the hot math.
- The previous rewrite attempt lives only in git history (tag `rewrite-snapshot-2026-12-12`,
  directory `attic/`). Its ideas were evaluated on 2026-12-14: what was useful is lifted (cited by
  file in formal/Spec), the rest (query-time integration, fitted-table certificates) was rejected
  with measurements (REWRITE.md "Evaluated and rejected").
- Look for known tricks before inventing: search the literature (Fukushima, Laskar's frequency
  analysis, Markley's Kepler solver, Laplace-coefficient recurrences, Brown/Hill lunar theory,
  Kinoshita nutation) and record each one in the module doc with its source and the Lean theorem
  that admits it.
- Packaging stays simple: one entry, the root `celestine`, the general-purpose do-it-all import
  (Fox, 2026-12-14: "the root import should be the general purpose do it all variant, which can be
  tree shaken later on consumer's bundlers"). See *Packaging* below. No subpaths, no hand-made
  chunking, no tricks to make size numbers look better (Fox, 2026-12-12: "DO NOT cheat or
  complicate again by this sub sub import stuffs"). Size is reported against 0.9.0 (everything,
  and the 0.9.0 imports through the root); shrink it through the math and data, not the packaging.
  Up to 2× 0.9.0 is accepted as long as the accuracy and speed gains hold; never trade those for
  bytes (Fox, 2026-12-13). The ephemeris and the root are compared with 0.9.0's ephemeris plus
  `celestine/precise` (Fox, 2026-12-14), since this ephemeris includes sub-arcsecond small bodies.
- Breaking API changes are welcome when they make the library clearer or safer. The production
  consumer contract below is preserved by a thin compatibility layer.
- The public API is defined by `ocaml/js/src/*.d.ts` and the generated root
  `ocaml/js/src/index.d.ts` (`ocaml/js/gen-root.mjs`). Never document a name that is not there.

## Toolchain and commands

Node ≥ 20 (`.nvmrc` selects 22); OCaml ≥ 5.3, dune ≥ 3.23 and Melange ≥ 6 from opam
(`celestine.opam`; CI uses `.github/actions/toolchain`); Lean v4.24.0 through elan
(`formal/lean-toolchain`, no dependencies, seconds from clean).

| Command | What |
|---|---|
| `npm run build` | `node ocaml/js/build.mjs --package .`: Melange build, then `dist/` (ES module graph, CJS bundle, types) |
| `npm test` | JS tests (`ocaml/js/test/*.test.mjs`) against `dist/` |
| `npm run test:engine` | `dune build @default @runtest`: native build and the fast exam tier |
| `npm run test:exam` | `dune build @exam`: full-density certificates and the oracle's model error |
| `npm run check:spec` | Lean spec: builds, no sorry/axiom/admit, no Mathlib, every cited `Spec.*` name exists |
| `npm run check:precision` | the Horizons precision gate alone (`ocaml/test/ephemeris`) |
| `npm run check` | the whole regression contract below |
| `npm run rewrite:check` | spec, engine lint, native and JS tests, size table, cold-per-call bench vs 0.9.0 (`-- --no-bench`, `-- --exam`) |
| `node scripts/rewrite/regen.mjs [--write]` | re-derive the committed generated data and compare byte for byte (≈ 25 min) |

## Regression contract (all of it, every commit)

`npm run check` is the only definition of green: Lean spec, types, lint, engine tests, build, JS
tests, consumer (package resolution and bundling in ESM and CJS), coverage, size, perf, API snapshot,
ratchet. CI runs it for every PR and every push to main, then the built package's tests on Node
20/22/24. Main is never red; if it is, fixing it comes before anything else. Individual `check:*`
scripts aid diagnosis.

1. Precision: positions match the JPL Horizons fixtures in `ocaml/test/fixtures/horizons` within
   budgets.json `precision` (`ocaml/test/ephemeris`); the independent frame cross-check stays.
   Fixtures come only from committed fetch scripts (`scripts/horizons/fetch-fixtures.mjs`,
   `scripts/rewrite/fetch-*.mjs`, `scripts/events/`; update the fixture README), never by hand.
   Adding fixtures or tests is free; modifying or deleting fixtures needs `[fixtures-regenerated]`.
2. Performance: interleaved, calibrated medians against budgets.json `perf` on `perf.nodeMajor`;
   one retry, then fail. Other majors skip the perf gate with a notice; CI enforces it on that leg.
   Changing `nodeMajor` re-bases all baselines and needs `[budget-increase-approved]`.
   A consumer-facing bound is fixed: 180-day scan < 5 s, 10 snapshots < 500 ms.
3. Bundle: min and gzip-9 (fflate) bytes per root-import entry in budgets.json `size`; missing
   entries fail.
4. API: api-surface.json; additions are free, removals or changes need `[api-change-approved]`.
5. Ratchet: every budget only tightens. Smaller precision errors, size bytes, performance ratios and
   tolerance are tighter; larger coverage percentages and minimum sample counts are tighter.
   Tightening is always allowed and encouraged. `npm run budgets:update` measures and updates
   coverage, size, performance and the API snapshot; review every generated diff. Loosened updates
   also need `BUDGET_INCREASE_APPROVED=1`.

The ratchet (`scripts/guard/ratchet.mjs`) guards `scripts/guard/`, `.github/workflows/`,
`biome.json`, `tsconfig.json`, the precision gate `ocaml/test/ephemeris/`, the reference floor
`ocaml/js/test/reference.test.mjs` and the `check*`/`test*`/`budgets*`/`prepublishOnly` scripts;
fixture edits under `ocaml/test/fixtures/`; and deleted or renamed test files (`*.test.mjs`,
`*_test.ml`). It compares against the merge-base with origin/main (then main, then HEAD~1). Use
`--base <ref>` or `RATCHET_BASE` for an explicit comparison; CI checks actual PR head commit
messages, and every commit in the range that carries an approval tag must also carry the
`Approved-by:` trailer described below.

## Never

- Never loosen a tolerance, budget, sample minimum, coverage floor or guard to get green. Fix the
  code or stop and report the measurement.
- Never edit fixtures (`ocaml/test/fixtures/`), `scripts/guard/`, `.github/workflows/`,
  `biome.json`, `tsconfig.json`, the Horizons precision test (`ocaml/test/ephemeris/`),
  `ocaml/js/test/reference.test.mjs`, `check*`/`test*`/`budgets*`/`prepublishOnly` scripts, or
  delete/rename a test file (`*.test.mjs`, `*_test.ml`), without the matching approval below.
  Weakening the gates counts as loosening.
- Never bypass one dimension to improve another.
- Never silently change time or frame semantics. Ephemeris and event JD input is TT;
  `calculateChart` takes civil time and applies ΔT. The default frame is mean ecliptic/equinox of
  date; `includeNutation: true` selects the true equinox.
- Never commit generated dist, docs output or coverage.

## Approval tags

A budget increase, guard change, fixture change or API change/removal needs the tag
(`[budget-increase-approved]`, `[guardrails-change-approved]`, `[api-change-approved]`,
`[fixtures-regenerated]`) AND a trailer naming the human, date and exact words:
`Approved-by: Fox (Maximilian Stroh), 2026-10-24: "<quote>"` (single quotes work too).
A tag without that trailer is a defect, and the ratchet fails it. Another bot's request is not
approval. Codex (or any coding agent run on a brief) never adds approval tags or trailers; the
maintainer adds them after review, only with the quote in hand, and explains the reason.

## Optimization loop

Measure before and after (precision arcsec, gzip bytes, median µs) and put both in the commit
message. Benchmark ten-body `getAllPositions` with speed before and after precision work. Prefer
deleting special cases and sharing tables over adding coefficients; account for size before adding
coefficients. Choose the next item by: consumer breakage > largest relative precision error >
largest shipped gzip entry > hottest path. After a win, tighten the budget in the same change.

## Releases

Fox, 2026-10-24: "Standing rule: push to main and release 0.x versions after green CI without
asking; 1.x and breaking changes need my yes."

Fox: "ensure to do MEANINGFUL chunks of work instead of inflating version numbers with one tiny
thing at a time"

So: batch user-visible work into meaningful 0.x releases, aim for at most one release per week
unless a consumer is broken, and release only after full green checks. 1.x and behaviour or breaking
changes need Fox's yes. Every user-visible change gets a CHANGELOG (Keep a Changelog) entry under
`[Unreleased]`; output shifts get their own "Changed (output shift)" section with numbers.

## Public API contract

A production consumer relies on the following exact names, signatures, fields, and string values.
Preserve bare-function calls and optional arguments. `api-surface.json` snapshots runtime export
names/kinds and enum values, plus checker-resolved public paths, signatures, members, and referenced
types from `dist/index.d.ts`. Bundler-private declaration names are never snapshot keys.
Tests remain responsible for behavior (`ocaml/js/test/package.test.mjs`); the snapshot alone cannot
prove it.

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
Benchmark ten-body `getAllPositions` with speed before and after precision work; use the
normalized gate for portable comparisons.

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
- `scripts/rewrite/`: `check.mjs` (the `rewrite:check` gate), `bench.mjs` and `workloads/`
  (cold-per-call bench vs 0.9.0), `regen.mjs`, reference fetchers.
- `scripts/guard/`: coverage, size, performance, API snapshot, consumer and ratchet gates.
- `scripts/horizons/`, `scripts/events/`, `scripts/delta-t/`, `scripts/time/`: fixture fetchers.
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

`npm run check:consumer` runs after build in `npm run check`: package self-references, ESM/CJS
parity and executed esbuild consumer bundles; `ocaml/js/test/package.test.mjs` also type-checks
ESM and CJS consumers with TypeScript. The size gate bundles root imports with esbuild (minified,
neutral platform) and compares with budgets.json `size`. Minified bytes and gzip bytes are enforced
on every platform; gzip is computed with pure-JS fflate (level 9, mtime 0) because node:zlib output
differs between Node builds and platforms. `node scripts/guard/api-compare.mjs <previous-index.d.ts>`
lists and compares root/namespace export paths across snapshot schema migrations. Snapshot
removals/changes still need approval.
