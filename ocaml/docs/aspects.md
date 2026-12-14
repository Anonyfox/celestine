# Aspects (module 10)

Spec: [formal/Spec/Aspects.lean](../../formal/Spec/Aspects.lean). Engine: [aspects.ml](../lib/aspects.ml).
Binding: [aspects.mjs](../js/src/aspects.mjs). Root namespace `aspects` (the package has one entry, `celestine`) (main's full surface:
separation helpers, orbs and strength, `detectAspect`, `findAllAspects`, `calculateAspects`, filters,
summaries, formatting, all seven pattern detectors, `findPatterns`, enums, tables).

## Formulas

| Piece | Lean | Statement |
|---|---|---|
| Separation | `separation`, `separation_range`, `separation_symm`, `separation_add_turns` | `|signedDeg(b − a)|` ∈ [0, 180], symmetric, turn-invariant |
| Metric | `separation_le`, `separation_triangle` | the least `|b − a − 360k|`; triangle inequality |
| Runtime forms | `separation_of_norm`, `signed_of_norm`, `signedDeg_unique` | one fold of the normalised difference |
| Matching | `Matches`, `best`, `best_some`, `best_none` | `|sep − A| ≤ orb`; first type of least deviation wins, none iff nothing matches |
| Strength | `strength`, `strength_range` | `⌊100(1 − dev/orb) + ½⌋` ∈ [0, 100] |
| Applying | `absRate`, `sepRate`, `devRate`, `abs_local`, `sep_local`, `dev_local`, `applying_iff`, `devRate_equal_speeds` | the deviation is exactly `dev₀ + rate·t` on some (0, δ); applying ⇔ rate < 0 |
| Out of sign | `signSeparations`, `outOfSign`, `signSeparations_harmonic`, `exact_in_sign` | admissible sign distances are `{k, 12 − k}` for aspects of 30k° |
| Patterns | `GrandTrine`, `TSquare`, `GrandCross`, `Yod`, `Kite`, `MysticRectangle`, `grandCross_tSquares`, `kite_grandTrine`, `exact_grandTrine`, `exact_tSquare`, `exact_yod` | combinatorics on the aspect relation; each one realised exactly on the circle |

Applying with bodies at `λᵢ + vᵢt`: let `y = signedDeg(λ₂ − λ₁)` and `w = v₂ − v₁`.
`sepRate = −|w|` at `y = −180`, otherwise `absRate(y, w)`. Then `rate = absRate(|y| − A, sepRate)`.
`absRate(a, b)` is `b`, `−b` or `|b|` for `a > 0`, `a < 0` or `a = 0`. These are all sign tests: no
second evaluation and no division.

## Tricks

- Longitudes are normalised and their signs found once per body, not per pair (main runs 8 `fmod`s
  per pair, 16 with speeds). Inputs already in range skip the remainder.
- The requested types are resolved once per call into (index, angle, orb) triples. The default
  request is a constant table.
- Out of sign is one bit test against a mask per type.
- `findAllAspects` uses a stable merge sort into the result array, with insertion sort below 9
  elements. That matches main's stable `Array.prototype.sort` order.
- Patterns: each call interns body names to integer ids once (string equality, as main compares) and
  buckets the aspects by type in input order. Grand trines read a table of the first trine between two
  trine bodies. `findPatterns` shares one index and one set of grand trines across all detectors.
  Every iteration order is main's, so the output is the same patterns in the same order with the
  same aspect objects.
- JavaScript `null` (the `isApplying` field, the "no aspect" result) is passed in by the binding,
  because OCaml cannot write it portably.

## Differences from main (main is wrong in each)

1. **Applying/separating.** Main compares the deviation now with the deviation one day later. Any
   aspect that perfects, or any pair that crosses 0° or 180°, within that day reads as separating.
   Example: the Moon 2° before an exact square at 13°/day. The rewrite uses the instantaneous rate
   (`applying_iff`). In 30,000 seeded charts (364,245 aspects, one fast body per chart), 37,269 flags
   differ. Every one was confirmed by a step of at most 1e-6 day inside the linear piece, except 372
   within 1e-10° of exact, which no step can resolve.
2. **Normalisation.** Main's `normalizeAngle` snaps [360 − 1e-4, 360) to 0, which puts 359.99995° in
   Aries. Its rounded `((x % 360) + 360) % 360` can also move a body across a sign boundary, which
   flips out-of-sign. The rewrite is exact. Separations still snap below 1e-4° as main documents.
3. **Pattern bodies.** Main's duplicate checks call `.sort()` on the bodies of patterns it has
   already returned. Those are T-squares, yods and mystic rectangles, and for the second assignment
   of a rectangle also its description. The rewrite keeps the construction order, where the T-square
   apex is last as its description says. Everything else is identical, including the aspect object
   references.
4. Unknown aspect type names in `aspectTypes` are skipped; main throws on them.

## Exam (native and JS)

- Native ([aspects_test.ml](../test/aspects/aspects_test.ml)): 300,000 seeded pairs for range,
  symmetry, the definition, the bit-exact runtime fold and the triangle inequality; 300,000 applying
  flags against a 1e-7-day step of the geometry; `findAllAspects` against pair-by-pair detection on
  2,000 seeded charts and configs, with stable order; exact realisations of all seven patterns at 36
  rotations; main's separation, sign, orb, strength, out-of-sign and applying cases.
- JS ([aspects.test.mjs](../js/test/aspects.test.mjs)), against main's build: 500,000 seeded pairs for
  every separation helper; 30,000 charts (seven kinds of config) for `findAllAspects` field by field, plus
  `calculateAspects`; all eight detectors on 6,000 synthetic aspect lists (duplicates, self-aspects)
  and 6,000 wide-orb charts; matching, orbs, strength, penalty, filters, summaries, formatting and
  every table `deepStrictEqual`.

## Measured (arm64 macOS, Node 24, 2026-12-12)

| Workload | main ns/call | rewrite ns/call | ratio |
|---|---:|---:|---:|
| angularSeparation | 12.0 | 4.9 | 0.404 |
| findAllAspects (10 bodies, speeds) | 5850.9 | 1381.3 | 0.235 |
| findAllAspects (all 14 types, custom orbs) | 14629.5 | 2652.9 | 0.184 |
| calculateAspects (10 bodies) | 7200.0 | 1505.1 | 0.211 |
| findPatterns (12-body wide-orb list) | 12723.8 | 7181.9 | 0.565 |
| detectGrandTrine + detectTSquare + detectGrandCross | 7765.1 | 5345.7 | 0.689 |

| Import | main min / gzip | rewrite min / gzip | gzip ratio |
|---|---:|---:|---:|
| findAllAspects | 4128 / 1432 | 4044 / 1952 | 1.363 |
| calculateAspects + three detectors | 6342 / 2207 | 9059 / 3738 | 1.694 |
| whole surface | 12091 / 3904 | 19047 / 6928 | 1.775 |

The growth comes from code, not data. The pattern detectors are specialised loops on integer ids
rather than closures over strings. Melange's array allocator pulls about 330 minified bytes of its
exception runtime into the bundle: OCaml has no portable way to create a JS array of computed
length without it.
