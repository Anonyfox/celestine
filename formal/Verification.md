# Ephemeris verification on ocaml-rewrite

**The production proof requirement is still open.** The current OCaml and Melange builds retain centered speed samples and the old fits. The counterexamples below concern the deployed models. The continuous fits and Cartesian repair are research candidates in this directory.

## Reproduce

From the repository root, with the rewrite dependencies, Lean toolchain and mathlib cache installed, run the following. Omit the final two arguments to use the Node on PATH. The solver reads cached Horizons responses or fetches missing data. No production table is written.

```sh
uv run --python 3.13 --with numpy --with scipy formal/verify_ephemeris.py /path/to/node20 /path/to/node24
```

[verify_ephemeris.py](verify_ephemeris.py) builds the Lean library, builds the native harmonic test and Melange modules, checks both generated tables, then regenerates and checks the five proposed central fits. The [runtime measurements](Analytic.md#reproduction) are separate. The following distinctions matter.

* `lake build` checks the general theorems, [boundary and rejection cases](Celestine/AuditCases.lean), and a finite-input overflow example. It does not read the OCaml tree.
* [coefficients.py](coefficients.py), [host_grid.py](host_grid.py) and [fit_certificate.py](fit_certificate.py) emit and check Lean declarations in `formal/.lake/{Deployed,HostGrid,Candidate}.lean`. They use `native_decide` for the large finite computations. This trusts the Lean native evaluator. The last selected Node version overwrites the corresponding temporary declarations.
* The OCaml parser, dependency discovery, extraction of strings and rationals, and capture of values from [generated modules](decoded.mjs) are external to Lean. The comparisons use exact rational values of binary64 numbers, identifying the two zeros. They do not model NaN payloads, signed zero, or every action of an optimizing compiler.
* [Analytic.md](Analytic.md) records the model, physical references and held-out sample. Agreement with a numerical ephemeris is an empirical result.

## Finite arithmetic

[Binary64](Celestine/Binary64.lean) proves that a finite dyadic passing the two midpoint inequalities is a global nearest representable value. The predecessor spacing halves at a power of two above the minimum normal. [Roundoff](Celestine/Roundoff.lean) bounds the error for an exact finite input of magnitude at most the largest finite word by max(|x| / 2⁵³, 2⁻¹⁰⁷⁵). The second term covers gradual underflow.

[Machine](Celestine/Machine.lean) proposes a value and verifies the inequalities with integers. The check requires an even significand on ties. The soundness theorem establishes nearest value for every successful addition, subtraction, multiplication, division or fused multiply-add, and for each instruction of a successful trace. [Root](Celestine/Root.lean) compares squared midpoints for square root. Failure to find a finite certificate returns `none`. These theorems concern the specified instructions. There is no certified translation from the full OCaml program into those instructions.

[Limits](Celestine/Limits.lean) proves that TT JD 2⁶⁰⁰ is representable, yet the quadratic eccentricity term in Moon_model.evaluate exceeds 2¹⁰²⁴ after rounding the epoch subtraction, century division, literal and first multiplication. The experiment is a domain counterexample, far outside any physical use. No claim of finite results on every finite input can hold for that formula.

## What was checked against the tree

The dependency closure of ephemeris.ml contains 56 local modules, including unused definitions from shared modules. The parser supplied 3,951 floating literals and 845 integer literals. Lean checked each floating magnitude against its exact decimal or hexadecimal source rational and each integer magnitude against 2³⁰. The sign of a negative value preserves nearest distance by reflection.

| Input | Finite checks |
| --- | --- |
| [Packed](Celestine/Packed.lean) | All 29,350 signed entries of 12 printable streams and all 1,333 patches of 15 Rice-coded fits. The checker validates references, padding, offsets, intermediate integer bounds and complete consumption. A second decoder supplies the expected integer rows. |
| [Spectra](Celestine/Spectra.lean) and [StateTables](Celestine/StateTables.lean) | Frequency predictors, shared Earth rows, tagged and direct spectra, decimal VSOP scales, quadratures, giant mode recovery, Neptune patches, small-body dates and physical scaling. |
| [LunarTable](Celestine/LunarTable.lean) | Angular key inverse, shared frequency accumulator, amplitudes, phases and paired coefficients. Taylor checks on the host sine and cosine of each rounded phase offset give absolute errors at most 2 × 10⁻¹⁸ and 5.7 × 10⁻¹⁷ respectively. |
| [GridCertificate](Celestine/GridCertificate.lean) | All 257 quadrant ordinates, reflection into 1,024 entries, and the implication from the existing native test threshold to the 4 × 10⁻¹⁶ rotation premise. Captured Melange and Python libm quadrants have an absolute bound of 2.011 × 10⁻¹⁶ against real sine. The independent MPFR table has a bound of 5.91 × 10⁻¹⁷. The native executable measured a maximum difference of 1.11 × 10⁻¹⁶ from that table. |

The two Melange runs each matched 112,427 decoded values and dimensions, plus 3,095 signed uncompressed table entries in source order. This includes repeated values, such as the full and high spectra. The private tables were read from the generated JS tree. The native harmonic test and catalogue parity checks exercise native OCaml separately. They do not capture every private native coefficient.

## Continuity of the five small bodies

The Chiron byte witness in [Limits](Celestine/Limits.lean) selects rows 6 and 7, verifies the 731-grain offset and both radius lists, and connects them to [chiron_jump](Celestine/Joins.lean). The deployed residual drops by 30 quanta at JD 2451596.5 TT. At reception JD 2451596.5582 the deployed result still reports retrograde motion while Horizons gives direct motion. See the [independent comparison](Analytic.md#a-counterexample-in-the-packed-coefficients).

For the proposed 866-patch fits, exact equality in integer coefficient space alone did not guarantee equality of the binary64 results. [FitMachine](Celestine/FitMachine.lean) checks both normalized endpoints of every patch. It also checks widths and directory dates in TT days. The two evaluation orders use separate multiply and add operations.

| Candidate | Coordinate joins | Early scaling value mismatches | Early scaling rate mismatches | Late scaling mismatches, either field |
| --- | ---: | ---: | ---: | ---: |
| Chiron | 378 | 131 | 211 | 0 |
| Ceres | 381 | 273 | 298 | 0 |
| Pallas | 828 | 406 | 569 | 0 |
| Juno | 615 | 355 | 466 | 0 |
| Vesta | 381 | 246 | 316 | 0 |
| Total | 2,583 | 1,411 | 1,860 | 0 |

Keep coefficients integral through Clenshaw. Normalize the tangent by the width in days before multiplying by the common conversion factor. [same_rate](Celestine/FitMachine.lean) explains why this order works at unequal widths. The trial verifies exact integer endpoint results before conversion and equal finite values afterwards. It makes no claim about every interior tick, branch selection at emission time, or C¹ continuity of a discrete floating-point function.

## Higher derivatives of the Cartesian fits

The observer's aberration uses velocity. Quadratic light-time extrapolation uses acceleration, and differentiating the extrapolation needs jerk. [Jets](Celestine/Jets.lean) differentiates Clenshaw through order three. The independent checker uses the endpoint formulas for each Chebyshev mode. Counts below are unequal pairs before physical scaling. All patches in a given band have equal widths.

| Band | Coordinate joins | Position | Velocity | Acceleration | Jerk |
| --- | ---: | ---: | ---: | ---: | ---: |
| Earth | 9 | 9 | 9 | 9 | 9 |
| Venus | 9 | 8 | 9 | 9 | 9 |
| Mars | 9 | 7 | 9 | 9 | 9 |
| Saturn fallback | 9 | 8 | 9 | 9 | 9 |
| Jupiter centre | 141 | 0 | 0 | 141 | 141 |
| Saturn centre | 93 | 0 | 0 | 93 | 93 |
| Neptune centre | 21 | 0 | 0 | 21 | 21 |

The largest value step in the first four bands is seven quanta of 2 × 10⁻¹⁴ AU, about 2.094 cm. All nonzero-carrier bands have a single patch. This check is internal to each band and excludes changes between the full and fitted spectra at the outer dates.

[Selectors](Celestine/Selectors.lean) proves the existing clamped cubic derivative and the two Pluto taper intervals, including endpoints. A cubic gives zero slope at each end. Matching through jerk requires three vanishing derivatives. [SmoothJoin](Celestine/SmoothJoin.lean) proves that the following proposed blend has them at both edges, with no change outside the overlap.

```text
d = TT days from the shared date
u = (d + R) / (2 R)
w = u⁴ (35 + u (−84 + u (70 − 20 u)))
P = L + w (Q − L)
P′ = L′ + w (Q′ − L′) + 140 u³ (1 − u)³ (Q − L) / (2 R)
```

[Overlap](Celestine/Overlap.lean) recentres the two Chebyshev series about their shared date. It subtracts coefficients before bounding absolute values to retain cancellation. [OverlapRate](Celestine/OverlapRate.lean) includes the partition derivative and conversion to physical days. The following bounds hold over the full real interval for either neighboring polynomial. Metres use 149,597,870,700 m per AU. Bounds are rounded up and apply per Cartesian coordinate.

| Band | Half-width R | Position change, m | Velocity change, m/day |
| --- | ---: | ---: | ---: |
| Earth | 12 h | 0.015279 | 0.034069 |
| Venus | 12 h | 0.021025 | 0.046164 |
| Mars | 12 h | 0.021007 | 0.046084 |
| Saturn fallback | 12 h | 0.021238 | 0.047057 |
| Jupiter centre | 12 min | 0.007669 | 2.846765 |
| Saturn centre | 12 min | 0.013588 | 5.044167 |
| Neptune centre | 12 min | 0.000693 | 0.256791 |

These are trial widths. A narrow interval suppresses the effect of an acceleration mismatch where the value and slope already match. For an existing position jump the derivative penalty grows like 1/R. The wider interval limits this penalty. The bounds exclude floating-point evaluation, higher derivative disturbance, amplification by subsequent corrections, and agreement with Horizons.

## Open proof obligations

The generated `.lake/Arithmetic.tsv` lists source locations from the OCaml parser. This syntax inventory found 1,582 references to the four basic floating operators and 110 references to sine, cosine, inverse trigonometry, square root and hypot. Counts include unused definitions and exclude arithmetic internal to external functions. They cannot serve as coverage percentages.

1. Establish translation and control flow correspondence on both targets, including integer indexing, fused operations, angle reduction, signed zeros and exceptional inputs.
2. Bound all transcendental calls on their deployed domains. [ECMAScript Math.sin](https://tc39.es/ecma262/multipage/numbers-and-dates.html#sec-math.sin) and [Math.atan2](https://tc39.es/ecma262/multipage/numbers-and-dates.html#sec-math.atan2) permit implementation-dependent approximations. The finite table certificates do not bound arbitrary future calls.
3. Discharge regularity conditions at the remaining selectors, including full versus fitted spectra, adaptive Newton counts, clamp ties, antipodes, poles and zero ranges. Prove an error enclosure through the complete corrected public place and speed. A speed interval containing zero cannot certify a strict sign from the interval alone.
4. Only after the production proof requirement is met can an analytic build replace centered samples. It will need fresh end-to-end comparisons with held-out states, boundary tests, benchmarks and bundle measurements.
