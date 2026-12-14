# Working on Celestine

## Mission

The best astrology and astronomy engine: MIT, zero runtime dependencies, identical results in browser
and server. Order: correctness, then CPU, memory, bundle size. Large coefficient tables slow page
loads. Every public claim (README, npm, docs) is backed by a test, fixture or committed measurement
script.

## The rewrite (branch `ocaml-rewrite`) — read this first

A bottom-up, first-principles rewrite: **Lean spec → OCaml → Melange JS**. On this branch this
section overrides anything below that conflicts with it. The TypeScript in `src/` stays untouched
as the baseline and oracle until cutover. The plan, the module ladder and the status live in
[REWRITE.md](REWRITE.md); work only on the current rung there.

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
   `ocaml/test/oracle/` (e.g. high-order Taylor or Störmer integration from the epoch state). Lean
   proves the integrator's ingredients (force law, recurrences, remainder bounds); conservation laws
   (energy, angular momentum) are checked numerically. The oracle against the reference observations
   measures the **model error**. The oracle never ships.
3. **Derivation (D): transform the solution into a form you can evaluate cheaply at any date.**
   Closed forms, perturbation series in the fundamental arguments, secular theory, frequency
   decomposition of the oracle solution, reference-frame identities. Each transformation is a Lean
   theorem (identity or error bound) or a certified numerical bound against the oracle. If the cheap
   form needs derived constants, a committed generator (a dune rule) computes them from the inputs
   at build time. Derived files are never hand-edited and never committed by hand. The
   fast form is compared against the **oracle**, not against observations. That separates
   implementation error from model error.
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

### What may ship in the runtime

- **Irreducible inputs** (stage P), each with source and uncertainty, in `ocaml/lib/inputs/`.
- **Derived constants** produced by a generator from those inputs at build time (stage D), counted in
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

- **Speed:** generated JS must beat main's TypeScript on every comparable workload, measured
  cold-per-call: varying inputs per call, no cross-call state. "Warm vs cold" is not an excuse.
- **Accuracy:** as good as the speed budget allows; every claimed error comes from the Lean bound
  plus the measurement over the full reference set, never from a hand-picked sample.
- **Size:** as small as possible. Some growth for hand-crafted fast code is acceptable; growth
  from data tables is not. Derived constants must earn their bytes against computing them at runtime.

### Discipline (why this was reset)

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
  tree shaken later on consumer's bundlers"). It ships as an ES module graph without side effects
  (one file per module, generated by `ocaml/js/build.mjs --package`) plus one CommonJS bundle, so a
  consumer's bundler keeps only what is imported; the modules are its namespaces and every name is
  also exported flat. No subpaths, no hand-made chunking, no tricks to make size numbers look
  better (Fox, 2026-12-12: "DO NOT cheat or complicate again by this sub sub import stuffs").
  Size is reported against main (everything, and the main imports through the root); shrink it
  through the math and data, not the packaging. Up to 2× main is accepted as long as the accuracy
  and speed gains hold; never trade those for bytes (Fox, 2026-12-13).
  The ephemeris and the root are compared with main's ephemeris plus `celestine/precise`
  (Fox, 2026-12-14), since the rewrite's ephemeris includes sub-arcsecond small bodies.
- Breaking API changes are welcome when they make the library clearer or safer. The production
  consumer contract below is preserved by a thin compatibility layer at cutover.

## Regression contract (all of it, every commit)

`npm run check` is the only definition of green: types, lint, build, consumer smoke (ESM/CJS/TS, root
and all subpaths), tests with coverage (including precision and the examples), size, perf, API
snapshot, ratchet. CI runs it on Node 20/22/24 for every PR and every push to main. Use Node >=20;
`.nvmrc` selects Node 22. Main is never red; if it is, fixing it comes before anything else.
Individual `check:*` scripts aid diagnosis.

1. Precision: positions match the JPL Horizons fixtures in `src/ephemeris/__fixtures__/horizons`
   within budgets.json `precision`; the independent frame cross-check stays. Fixtures come only from
   `scripts/horizons/fetch-fixtures.mjs` (update the fixture README), never by hand. Adding fixtures
   or tests is free; modifying or deleting fixtures needs `[fixtures-regenerated]`.
2. Performance: interleaved, calibrated medians against budgets.json `perf` on `perf.nodeMajor`;
   one retry, then fail. Other majors skip the perf gate with a notice; CI enforces it on that leg.
   Changing `nodeMajor` re-bases all baselines and needs `[budget-increase-approved]`.
   A consumer-facing bound is fixed: 180-day scan < 5 s, 10 snapshots < 500 ms.
3. Bundle: min and gzip-9 (fflate) bytes per entry in budgets.json `size`; missing entries fail.
4. API: api-surface.json; additions are free, removals or changes need `[api-change-approved]`.
5. Ratchet: every budget only tightens. Smaller precision errors, size bytes, performance ratios and
   tolerance are tighter; larger coverage percentages and minimum sample counts are tighter.
   Tightening is always allowed and encouraged. `npm run budgets:update` measures and updates
   coverage, size, performance and the API snapshot; review every generated diff. Loosened updates
   also need `BUDGET_INCREASE_APPROVED=1`.

The ratchet compares against the merge-base with origin/main (then main, then HEAD~1). Use
`--base <ref>` or `RATCHET_BASE` for an explicit comparison; CI checks actual PR head commit
messages, and every commit in the range that carries an approval tag must also carry the
`Approved-by:` trailer described below.

## Never

- Never loosen a tolerance, budget, sample minimum, coverage floor or guard to get green. Fix the
  code or stop and report the measurement.
- Never edit fixtures, `scripts/guard/`, `.github/workflows/`, `biome.json`, `tsconfig.json`, the
  Horizons precision test, `check*`/`test*`/`budgets*`/`prepublishOnly` scripts, or delete/rename a
  `src/**/*.test.ts`, without the matching approval below. Weakening the gates counts as loosening.
- Never bypass one dimension to improve another.
- Never silently change time or frame semantics. Ephemeris JD input is TT; `calculateChart` takes
  civil time and applies ΔT (since 0.5.0). The default frame is mean ecliptic/equinox of date.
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
Tests remain responsible for behavior; the snapshot alone cannot prove it.

- Root namespaces: `time`, `zodiac`, `ephemeris`, `transits`, `aspects`, `chart`; root `CelestialBody`
  also serves as a type. Keep `aspects.findPatterns` for type-checked legacy scripts.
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
Benchmark ten-body `getAllPositions` with speed before and after precision work (historically
about 190 microseconds); use the normalized gate for portable comparisons.

## Repo map

- `src/`: time, zodiac, ephemeris, houses, aspects, chart, transits, progressions; colocated tests.
- `scripts/guard/`: coverage, size, performance, API snapshot, ratchet gates and comparison tests.
- `scripts/horizons/`: fixture fetching, coefficient audits, precision measurements.
- `scripts/bench/`: exploratory performance and size measurements.

## Packaging

The package has no import-time effects beyond constants and private caches (`sideEffects: false`).
Keep the ESM module graph and per-module `.d.ts` files; do not replace root namespace re-exports
with bundled getter objects. CJS uses one bundle and `.d.cts`, with small subpath wrappers.
Root and eight module subpaths must resolve in ESM, CJS, and TypeScript (types conditions first).
Ship readable JavaScript without sourcemaps; maps to unshipped source are not useful.

`npm run check:consumer` runs after build in `npm run check`: package self-references, ESM/CJS
parity, subpaths, and executed neutral-platform esbuild consumer bundles. The size gate also
resolves the published package exports: full, toJulianDate, eclipticToZodiac,
getMercuryPosition, calculateChart, getAllPositions through its namespace, and a realistic
combined consumer, plus subpath forms (`celestine/ephemeris` etc.): esbuild cannot tree-shake member
access on re-exported namespaces (`ephemeris.getMercuryPosition` via the root pulls the whole
ephemeris module tree; rollup/Vite can), so subpaths are the minimal-bundle path. Keep all existing entry keys when tightening via `check:size -- --update`.
Minified bytes and gzip bytes are enforced on every platform; gzip is computed with pure-JS fflate
(level 9, mtime 0) because node:zlib output differs between Node builds and platforms.
`node scripts/guard/api-compare.mjs <previous-index.d.ts>` lists and compares root/namespace
export paths across snapshot schema migrations. Snapshot removals/changes still need approval.
