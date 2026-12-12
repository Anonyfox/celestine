# UT1 and TT

The JD-based API uses ΔT = TT − UT1 in seconds. With UT1 Julian date U, the
model year is 2000 + (U − 2451545)/365.25 and the forward map is
F(U) = U + ΔT(U)/86400. On the 48 fitted intervals the inverse solves the affine equation directly.
In the polynomial eras it starts at the TT input T and applies
Uₙ₊₁ = T − ΔT(Uₙ)/86400 three times. Returning early when two iterates
are identical gives the same answer for a deterministic evaluation.
The legacy conversions that take an explicit year and month use a different
offset convention. This audit covers the JD-based API.

## Inverse guarantee

[DeltaT.lean](Celestine/DeltaT.lean) encodes all 58 model pieces with rational
coefficients. The 57 shared endpoints include the taper changes in 1000, 1501
and 1699 and all 49 dates in the interpolation table. Lean establishes a
bound of 27 seconds/year on each piece by bounding the change of each Horner
product and sum over its entire interval. It checks both one-sided values at
every join. The largest jump is exactly 1/400000000 second in the
decimal-coefficient model, at year −500.

In seconds the change between two nearby offsets is bounded by
q times the elapsed time plus J, where q = 27/31557600 and J = 2.5 ns.
Splitting the interval at the join makes this valid even for trial points
on opposite branches. With initial error E, forward numerical error f and
per-iteration numerical error r, the UT recovery error after three iterations
is at most

    q³ E + (1 + q + q²)(J + f + r).

The proof bounds E by 47001 seconds and keeps every iterate inside the
two adjacent pieces. It covers UT inputs within one day on either side of
**every** knot, and TT inputs within 133401 seconds of the same knot expressed
on the common JD axis. A separate successive-difference proof bounds
|F(inverse(T))−T|, even for a TT value in a real splice gap.

| Error in seconds | Upper bound |
|---|---:|
| Exact-arithmetic three-step UT recovery | 0.000000002501 |
| Exact-arithmetic TT residual | 0.000000002501 |
| Rounded UT recovery and rounded TT residual, each | 0.000040250 |

[DeltaTFloat.lean](Celestine/DeltaTFloat.lean) models the OCaml evaluation
order, including interpolation, both extrapolation formulas, the rounded
year, table decoding, and the final seconds/day conversion. Lean checks
symbolic polynomial equality between each evaluation graph and its rational
reference. An interval error calculation on every graph bounds evaluation at
the selected year by 1 ns. Allowing year rounding to select the other side of
a splice brings the complete offset bound to 4 ns. The final addition or
subtraction of two dates can cost half a JD step. The resulting per-conversion
arithmetic budget is 0.000020121 seconds.

The bridge to the binaries assumes finite binary64 round-to-nearest operations
in the checked range and the operation order represented in the graphs.
The proof project checks the numerical implications of those assumptions.
The audit reads the generated OCaml table, compares every stored ordinate
with the rational knots and checks the brackets of **all 228** year-index
buckets. Compilers, hardware and the astronomical observations are outside
the Lean kernel's verification boundary.

### Polynomial interiors

The kernel now checks coverage throughout model years **−2000 through 3000**. For every center in that range, the entire 200,000-second iteration radius fits inside two adjacent pieces, even allowing a rounded year to differ by 2 × 10⁻¹² years. The proof checks an exact rational cover and verifies against all 58 pieces which branches can own inputs inside each pair. The `catalog_offset` theorem gives the same **4 ns** offset evaluation limit throughout this domain when the selectors choose owning pieces and the operations satisfy the rounding model. The `all_models` theorem supplies the local modulus used by the three-step inverse bounds on polynomial interiors as well as splice neighborhoods. The fitted branch retains its distinct direct-inverse proof. [Domain and ownership](Celestine/DeltaT.lean) · [Floating-point theorem](Celestine/DeltaTFloat.lean)

## Executable accuracy

The audit compares main JS, generated JS and native OCaml with the rational
model exported by Lean. It checks 51,651 distinct input JDs. Besides the
knots, adjacent representable dates, day offsets and lookup boundaries,
9918 additional probes target half-integer rounding thresholds. Forward
error compares the returned TT to exact F(U). Inverse residual evaluates
exact F at the returned UT and subtracts the input TT.

| Maximum measured error | Seconds |
|---|---:|
| ΔT evaluation vs rational formula | 0.00000000000745 |
| Forward TT vs exact F(U) | 0.00002011657 |
| Exact F(returned UT) vs input TT | 0.00002011658 |
| UT → TT → UT | 0.00004023314 |
| TT → UT → TT | 0.00004023314 |
| Native vs generated JS conversion timestamps on these probes | 0 |

All three implementations reached the same maxima. The additional rounding
thresholds expose the one-step error.
For example, adjacent UT JDs 1538419.0002641375 and 1538419.0002641378 both
produce TT 1538419.1993810008. A single binary64 TT cannot encode which of
those two UTs the caller supplied.

The initial native ARM64 build disagreed with generated JS on 17 of the original 34,095 dates. The native compiler contracted polynomial multiply-adds, changing the last bit around a JD rounding threshold. The production kernel now materializes those products before the addition. Melange erases that barrier, and the complete generated JS distribution was byte-identical before and after the change. [OCaml 5.4.1 ARM64 instruction selection](https://raw.githubusercontent.com/ocaml/ocaml/5.4.1/asmcomp/arm64/selection.ml).

## Model agreement with Earth rotation

Absolute maximum and unweighted RMS in seconds. Both pinned USNO series are
included, including their overlap. The monthly and historic data helped
construct the fitted table. The Bulletin B daily check uses final UT1−UTC
observations and TT−UT1 = 69.184 − (UT1−UTC) for the stated post-2017 dates.
It omits month starts in the fitted period, and measures the time beyond the
last model knot separately. The daily series and monthly series share Earth
orientation information. [USNO ΔT products](https://maia.usno.navy.mil/products/deltaT)
and [daily Earth orientation data](https://maia.usno.navy.mil/ser7/finals2000A.all).

| Observations | Rows | Maximum | RMS |
|---|---:|---:|---:|
| USNO historic, 1657–1799 | 286 | 12.681097 | 6.908682 |
| USNO, 1800–1899 | 200 | 1.346667 | 0.462101 |
| USNO, 1900–1954 | 110 | 0.320000 | 0.103792 |
| USNO, 1955–2026 | 705 | 0.103977 | 0.033643 |
| Final Bulletin B, non-month-start days from 2017 through fitted endpoint | 3443 | 0.105619 | 0.042930 |
| Final Bulletin B, after endpoint through 2026-11-01 | 31 | 0.022187 | 0.015147 |

Before 1800 the model follows historical polynomials and the older USNO
tabulation differs appreciably. The last row measures one month of
extrapolation. All observation errors above are empirical.
The daily file used here had SHA-256
`74671baa82f08f085e122d98692ffd94e716f3329aef1d7187bb755d9ed77a7d`.

## Previous iterative implementation

Median ns per public call on Apple M5, Node 20.20.2 / 24.14.1 and native OCaml
5.4.1 release. The JS harness interleaves main and rewrite. Native values
are medians over five runs alternating the previous and corrected builds.
The modern workload uses each harness’s existing 1024 dates. The historical
inverse uses the same 1024 inputs across targets (years −2000 to 2092).
The old native compiler contracted operations in the polynomial path. The
new barriers incur intermediate allocations on ARM64. The modern table
interpolation path already evaluates its operations separately.

| Function | Node 20 main → rewrite | Node 24 main → rewrite | Native previous → corrected |
|---|---:|---:|---:|
| toTT | 25.35 → 12.87 | 18.17 → 12.09 | 6.99 → 6.93 |
| toUT | 59.71 → 21.60 | 45.21 → 21.53 | 15.73 → 15.69 |
| Historical toUT | 45.63 → 29.61 | 44.13 → 28.77 | 20.60 → 42.88 |

| Browser import | Main minified / gzip-9 bytes | Rewrite minified / gzip-9 bytes |
|---|---:|---:|
| toTT | 1154 / 669 | 1980 / 985 |
| toUT | 1186 / 691 | 2022 / 1004 |
| Both | 1230 / 702 | 2070 / 1020 |
| Full Time | 5502 / 2571 | 14355 / 6329 |

The indexed, predecoded rewrite and main’s incremental table scan have different
CPU and size costs. The two-function import isolates those conversions. Full
rewrite Time also includes explicit time-scale and civil-day/TZif APIs.

## Simplifying the inverse on the observed intervals

Use seconds on both axes. If the UT interval starts at L, spans H seconds,
and ΔT increases from A to A+R, a point at fraction w has coordinates

    U = L + wH
    T = L + A + w(H + R).

Thus w = (T − (L + A))/(H + R), and U = T − (A + wR). This requires
one segment lookup and one interpolation. Segment membership uses the
shifted TT endpoints, including for falling and flat lines. The runtime locates adjacent segments with a one-year index. Both timescales
use the same 228 buckets. An eighth-year shift puts their edges away from
the quarter-year knots. The final comparison uses the greatest
representable JD at or before the candidate TT endpoint.

Lean proves the identity and interval test and certifies positive TT widths
for all 48 segments. All 47 interior slopes change. Every interior knot
therefore carries information needed to reproduce this piecewise-linear
model. The largest absolute slope is 1.52 seconds/year. Production has
49 fitted knot values, a derived lookup index and historical polynomial
coefficients. The USNO observation rows, daily Bulletin B series, Lean
specification and audit are outside both published packages.

A second possible simplification uses the dimensionless slope k. On one
line, if D is the offset at U, evaluating that line at T gives D(1+k).
Multiplying by (1−k) recovers D with exact-arithmetic error |D|k².
Lean bounds this by 1.7 × 10⁻¹³ seconds using the fitted slopes and
the 70-second maximum endpoint magnitude. This bound precedes floating-point
rounding. The implementation uses the exact affine formula.

Discarding an iteration globally has a different result. At model year
−500.001, within one day of the −500 knot, two exact polynomial updates
leave between 3.80 and 3.81 ns of UT error. Lean verifies the input and both
evaluation points stay on the ancient branch. This exceeds the existing
2.501 ns exact-arithmetic guarantee.

### Direct inverse and binary64 guarantee

For a segment of UT width H seconds and offset rise R, store
s = R/(H+R) and c = (A−A·s)/86400 days. With UT epoch L and TT query T
both in Julian days, return T−(c+(T−L)·s). The day difference is exact on
this JD grid. Preparing the coefficients once leaves one multiplication,
one addition and the final date subtraction after the lookup. The native
multiply has an explicit rounding barrier to match generated JS.

[DeltaTInverse.lean](Celestine/DeltaTInverse.lean) checks width and magnitude
bounds for every fitted line. Its coefficient and evaluation lemmas compose in
`day_seconds`. Under the documented binary64 round-to-nearest contract the
offset evaluation error before the final subtraction is at most 10⁻¹⁰ seconds.
The returned UT is within 0.000020121 seconds of the exact rational inverse.
The UT and TT round-trip bounds are each 0.000040250 seconds. The proof
models the operation graph and its roundings. Executable parity and rational
oracle tests check the compiled artifacts. These guarantees concern the ΔT
model. Physical errors versus Earth rotation are tabulated above.

The two exact endpoint cutoffs are computed by the OCaml build tool.
`tick_margins` and `stable_floor` certify the outer cutoffs. For each interior
knot, subtracting half a JD tick before rounding the sum yields its exact
floor on the JD grid. `shifted_cutoff` and `nearest_cutoff` prove this even
with the decoded ordinate and both intermediate roundings. `bucket_coordinate` bounds reciprocal multiplication in the search
index and `bucket_table` checks the two candidate rows over both axes in
all 228 buckets. Polynomial extrapolations keep the earlier iteration and
its separate bounds near joins.

The native and JS unit tests share a seeded BigInt oracle over 1,728 inputs:
the first and last two representable TT inputs in every fitted interval and
32 generated interior queries per interval. They compare nearest UT,
absolute error and native/JS parity. The separate Python audit verifies the
fixture against the Lean model, tests half-ULP thresholds, and compares
both binaries against a rational inverse and independent observations.

On 48,517 fitted TT queries, main returned a strictly more distant UT 125
times. The direct inverse returned a nearest UT on every query. Two exact
ties selected the other equally distant value from rational round-to-even.
The maximum absolute inverse error was 0.00002011656762 seconds. Across
51,651 dates, generated JS and native agreed on all conversion timestamps.

| Browser import | Previous min / gzip-9 | First prototype | Direct inverse |
|---|---:|---:|---:|
| toTT and toUT | 2070 / 1020 | 2320 / 1146 | 1962 / 1089 |
| Original Time exports | 7816 / 3667 | — | 7568 / 3647 |
| Full Time | 14355 / 6329 | 14613 / 6450 | 14033 / 6265 |
| deltaTAt | 1950 / 976 | — | 1656 / 942 |

Median nanoseconds per public inverse on Apple M5, release OCaml 5.4.1.
Node interleaves all three implementations in the same process, rotating
their order across 16 rounds. Native medians use five alternating runs of
the previous and direct executables. The mixed workload is the same set of
1,024 TT inputs on all targets.

| Workload | Main JS | Previous rewrite | Direct inverse |
|---|---:|---:|---:|
| Node 20.20.2 modern | 54.91 | 19.61 | 10.24 |
| Node 24.14.1 modern | 46.94 | 21.37 | 10.88 |
| Native modern | — | 14.86 | 4.09 |
| Node 20.20.2 mixed | 42.33 | 27.56 | 26.17 |
| Node 24.14.1 mixed | 45.43 | 30.50 | 29.44 |
| Native mixed | — | 42.48 | 43.03 |

The first affine prototype took 33.28 ns against 30.01 ns for the previous
rewrite on mixed-era Node 24. The final paired current/previous ratio was
0.970, with middle quartiles 0.961–0.979. Modern Node 24 gave 0.502
(0.492–0.513). Native mixed increased by 0.55 ns. The model's 48
immutable rows and annual index are prepared eagerly. Timing measures calls;
bundle measurements include the table and its initialization.

The ten-body control with speeds measured 68.85 / 27.10 / 27.21 µs
(main / previous / current) on Node 20 and 69.38 / 27.50 / 27.07 µs
on Node 24. Native previously took 15.23 and 15.90 µs in the two runs;
current took 15.32 and 15.96 µs. Two geometry consumers reuse the existing
nearest-binary64 π constant so a π-only import can discard the float runtime
initializer. [Constant and magnitude checks](Celestine/AngleConstant.lean).

### Release checks

The root check passed on Node 20 and 24. Both rewrite runs passed their
Time, Ephemeris and chart size checks, rational properties, data fixtures and
native parity. The broader rewrite suite had 186 passing tests and two
pre-existing bundle failures on each Node major. The original Events import
measured 263,558 minified / 181,791 gzip bytes against 262,739 / 181,360.
The progressed-aspect timing import measured 237,035 / 170,788 against
237,139 / 170,741. Before this change those entries measured 263,724 /
181,749 and 237,202 / 170,777 respectively. The size limits are unchanged.

## Reproduce

Build the preview and main distribution. From the repository root:

```sh
(cd formal && lake build)
dune build ocaml/test/fixture_reader.exe
python3 formal/check_delta_t.py --iers /path/to/finals2000A.all
node ocaml/js/bench-time.mjs dist/time/index.js toTT
node ocaml/js/bench-time.mjs dist/time/index.js toUT
node ocaml/js/bench-time.mjs dist/time/index.js historicalToUT
dune exec --profile release ocaml/bench/time_bench.exe
```

Save the previous package build before rebuilding and pass its `time.js`
as the fourth argument to the JS benchmark for the three-way comparison.
The [earlier prototype patch](experiments/affine-inverse.patch) records the
initial experiment. Run the Python audit and benchmark with each Node major on PATH. The
optional IERS input adds the daily rows. The committed USNO observations and
all mathematical comparisons work offline after installing the Lean toolchain.
