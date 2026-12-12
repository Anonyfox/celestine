# Harmonic arithmetic

## What the bounds measure

The rewrite has two fast paths for finite binary64 phases up to 2²⁰ radians in absolute value. Each bound compares an individual component with the real sine or cosine of the supplied angle. Outside the interval both paths use platform trig.

| Kernel | Uniform absolute error | Use |
|---|---:|---|
| Phase grid | 1.4 × 10⁻¹⁵ | VSOP spherical and barycentric series, lunar harmonics |
| Two-chain polynomials | 3.5 × 10⁻¹⁵ | Pluto and lunar points |

### Phase grid

The 1,024-cell grid stores one sine per cell. A quarter-turn shift supplies cosine. Only 257 entries require host sine calls, once on first use. Native domains can publish equivalent immutable grids concurrently. The grid occupies 8 KiB of binary64 payload.

[GridError](Celestine/GridError.lean) checks the split π/512 reduction for rounded and fused operations. The cell index stays below 171 million in magnitude. The head product is exact, the residual stays within 0.00307 radians and its reduction error is at most 10⁻¹⁶ radians. For inputs already in grid steps the residual is below 0.00614 radians with error at most 3 × 10⁻¹⁸. [PhaseGrid](Celestine/PhaseGrid.lean) handles signal periodicity and large whole turns.

The degree-five sine and degree-four cosine polynomials come from the same complex exponential. Lean bounds truncation and the rounded operation graph. The final rotation contributes at most 1.3 × 10⁻¹⁵ including those errors, **assuming each grid entry is accurate to 4 × 10⁻¹⁶**. On native ARM64 and Node 20/24 all 1,024 entries were within 1.11 × 10⁻¹⁶ of the rounded MPFR oracle. The oracle itself rounds within 2⁻⁵⁴. Other hosts must meet the same premise. The proof does not verify the compiler or the host math library.

### Two-chain polynomials

| Step | Statement checked by Lean |
|---|---|
| Shifted quotient | Adding 1.5 × 2⁵² puts the quotient in an integral binade. The selected integer is within half a unit of the product supplied to that addition. Either nearest tie choice is safe. |
| Remainder | The high-word product fits exactly in the significand. The two stored words sum to within 10⁻²⁶ of π. After all operations the remainder has magnitude at most 1.571 radians and differs from the exact remainder by at most 4 × 10⁻¹⁶ radians. |
| Polynomial | Compare the actual binary64 coefficient words with a degree-23 Taylor expansion of exp(ir). Bound their difference over the whole interval in the Bernstein basis. Bound rounding in the actual evaluation graph separately. The resulting component error relative to the reduced argument is at most 3.1 × 10⁻¹⁵. |
| Reconstruction | The integer's low bit gives the sign for negative and positive indices. Sine and cosine are 1-Lipschitz. Adding the argument and polynomial error bounds gives the final result. |

Native ARM64 uses fused instructions in the reducer and polynomial chains. A fused product enters the final rounded addition exactly. The operation graph also allows separately rounded products, as emitted by Melange. The rounding and finite-word contracts specify IEEE binary64 semantics. The Lean build checks the mathematics under those contracts. Independent tests exercise the compilers and the generated code. [Range reduction](Celestine/HarmonicReduction.lean) · [Polynomial certificates](Celestine/HarmonicPolynomial.lean) · [Composition](Celestine/HarmonicSeries.lean)

## Sums and rates

For each stored triple, the model value is A cos(B+Cτ) and the rate per unit τ is −AC sin(B+Cτ). Summing those terms gives each order. Reverse Horner updates the value to Vτ+S and the derivative to Dτ+V+S′, using the old V. Lean proves the derivative identity for arbitrary finite lists. The arithmetic propagation includes the rounded phase, coefficient product, trigonometric value, summation order, Horner operations and final division. The two output scales are 10⁸ for the value and 10⁸ × 365250 for the rate per day.

The following conservative bounds use the **exact stored binary64 coefficients** and **|τ| ≤ 0.5** Julian millennia relative to J2000. Every phase in these seven tables stays on the proved fast path throughout that domain. The numeric audit conservatively keeps the larger 3.5 × 10⁻¹⁵ component allowance even for series that now use the grid. Entries round outward. The audit evaluates the bound recurrence with rational arithmetic and rounds intermediate upper bounds upward. Longitude and latitude use radians, distance uses AU.

| Series | Value error | Full rate error per day |
|---|---:|---:|
| Earth longitude | 1.70 × 10⁻¹¹ | 6.04 × 10⁻¹⁶ |
| Earth latitude | 2.92 × 10⁻¹⁷ | 6.25 × 10⁻¹⁸ |
| Earth radius | 2.33 × 10⁻¹⁴ | 2.86 × 10⁻¹⁶ |
| Solar-series longitude | 2.09 × 10⁻¹¹ | 6.32 × 10⁻¹⁶ |
| Mercury longitude | 6.76 × 10⁻¹¹ | 1.56 × 10⁻¹³ |
| Mercury latitude | 5.57 × 10⁻¹³ | 6.20 × 10⁻¹⁴ |
| Mercury radius | 2.96 × 10⁻¹³ | 2.68 × 10⁻¹⁴ |

The selected rate used for Mercury light time takes the mean plus six order-zero harmonics. Its longitude arithmetic error is at most 1.50 × 10⁻¹³ rad/day. Bounding the omitted terms by absolute amplitude gives a much larger **8.10 × 10⁻⁴ rad/day** possible difference from the full model derivative. Neither figure bounds the public apparent longitude speed, which also includes light time, observer motion and the speed sampling method. Finite-difference bounds require both samples to be on the same unwrapped angle branch. Astronomical accuracy relative to Horizons is a separate measurement.

## Reproduction

Run `lake build` in `formal/`. From the repository root, `uv run formal/check_harmonics.py` checks the stored coefficient words, Bernstein certificates, interval report and committed MPFR fixture. Fixture generation repeats at 256 and 512 bits and requires agreement on every output rounded to binary64. The reference sums powers in ascending order and differentiates each term directly. Runtime packages contain no test vectors or MPFR dependency.

Run `npm --prefix ocaml/js run build` and `dune runtest` for the native checks. Execute `_build/default/ocaml/test/harmonic_accuracy/generated/ocaml/test/harmonic_accuracy/accuracy.js` with either Node major for the Melange checks. Both run 170,089 phase probes against platform trig, 72 difficult MPFR phases, and 63 MPFR series cases covering both full and selected rates. The platform-trig sweep also exercises Phase_grid. [Fixture generator and numeric audit](check_harmonics.py) · [Shared test](../ocaml/test/harmonic_accuracy/accuracy.ml)

## Cartesian frames

The first frame proofs establish squared-radius preservation under spherical conversion and obliquity rotation, including poles and zero radius. For a radius of at most 100 AU and trig component errors at most 3.5 × 10⁻¹⁵, the rounded spherical conversion contributes at most 8 × 10⁻¹³ AU to either planar coordinate and 4 × 10⁻¹³ AU to z. The rotated y and z components stay within 2.4 × 10⁻¹² AU under those assumptions. Six MPFR frame cases exercise the actual native and JS public calculations. The current frame implementation uses platform trig. The component theorem consequently has an explicit host-trig premise. [Frame proofs](Celestine/EphemerisFrames.lean)

## First-pass measurements

Median microseconds per ten-body query against main `c71bcc7e9572` on arm64 macOS. Both versions use the same workload in `node ocaml/js/bench-ephemeris.mjs --bodies Sun,Ten`. The two native measurements come from the corresponding interleaved release-profile run.

| Runtime | Main, positions | Rewrite, positions | Main, speeds | Rewrite, speeds |
|---|---:|---:|---:|---:|
| Node 20.20.2 | 43.293 | 23.574 | 68.572 | 30.052 |
| Node 24.14.1 | 42.602 | 22.540 | 67.847 | 28.999 |
| Native in Node 20 run | — | 13.901 | — | 16.782 |
| Native in Node 24 run | — | 13.888 | — | 16.730 |

Six implementation experiments covered sharing the fourth power, separating paired and value-only loops, skipping a leading constant, combining those changes, hoisting the selection cutoff, and linear Horner evaluation. Separate loops reduced Node 24's Sun-with-speed median from 3.171 to 1.769 µs, while native rose from 1.144 to 1.165 µs. Combining the loops with constant skipping also exceeded the Sun size cap. Linear Horner saved 24 gzip bytes in full Ephemeris but regressed some native and Node workloads. Those trials retained the original kernel. The second pass below pairs loop splitting with the smaller grid polynomials.

The frame rotation now reuses each obliquity sine and cosine within a vector. Median nanoseconds per vector changed from 16.41 to 14.34 native, 29.91 to 30.06 on Node 20 and 25.97 to 25.49 on Node 24. Run `node ocaml/js/bench-frames.mjs /path/to/previous/dist/ephemeris.js` for the interleaved JS comparison. Build `ocaml/bench/frame_bench.exe` in release mode on each version and alternate invocations for native. Full Ephemeris decreased from 232,227 to 232,215 minified bytes and from 168,446 to 168,442 gzip bytes. Reproduce with `node ocaml/js/size-ephemeris.mjs`.

## Second pass

[OrbitKernel](Celestine/OrbitKernel.lean) gives identities for Fourier carriers, their first and second derivatives, the derivative prefix in a flat triple array, retarded time, solar bending and packed integer joins. A bound on an omitted term alone does not justify dropping a frequency. All retained terms still contribute to the value. The grid rotation serves both the prefix and the rest of the order. The second loop avoids derivative work. A trial with one conditional inside the loop took 1.80 µs per Sun with speed on Node 24, compared with 1.30 µs for the split grid trial.

The giant planets share the same solar displacement in a multi-body query. For their speed, differentiate the solar deflection along the moving ray and observer. At the opaque-disc clamp equality the code selects the tangent of the clamped branch. When q·e is negative, evaluate the denominator |q||e| + q·e as |q × e|² / (|q||e| − q·e). That avoids subtracting nearly equal magnitudes at conjunction. The independent [MPFR check](check_bending.py) uses the original direct sum and symmetric differences at two precisions. Across 21 synthetic rays, the largest difference from the rounded references was zero AU in position and 1.53 × 10⁻¹⁶ AU/day in velocity, rounded up. This checks the deflection primitive in Melange. It is not a bound on the final apparent rate.

The generator already enforces equal endpoint position and velocity on adjacent, equal-length Chebyshev patches. In integer nano-AU, the right patch's linear coefficient is fixed by the derivative and its constant coefficient by position. The decoder recovers 468 integers from 78 joins. Both targets fingerprint all 4,560 restored coefficients. The preceding streams and the new decoder also agreed exactly on all 504 Fourier values. This is lossless relative to the old quantized data.

### Solar inversion

Within TT JD 2378497–2524594 a fixed mean-frame solar target can be enumerated as an integer number of turns plus its wrapped angle. If a target is close enough to an endpoint to leave membership ambiguous, the original sweep retains full ownership of the window. Otherwise the affine longitude determines which turns to solve. Progressions share the enumeration and inverse, with their own offset and target-time filtering. Nutated and relative tracks retain the bracketed search.

Lean proves the unique-crossing criterion for a continuous, strictly increasing longitude with bounded endpoint errors. It proves the integer enumeration and a contraction factor of at most 0.096 per frozen-slope step plus arithmetic error, assuming both the tangent and secant stay in [0.94, 1.03] degrees/day. The [coefficient audit](check_bounds.py) checks the real model's excursion and speed envelope. The proof does not certify every rounded operation in the event pipeline, convergence of every seed or the accuracy of the physical orbit.

The 4,800 solar ingresses over that entire interval agree with the public forward longitude within 3 × 10⁻¹⁰ degrees on native and Melange. Compared with the previous JS search, the largest date change was one representable JD step, 40.24 µs rounded up. In 84 differential windows all 708 events retained their timestamps. The 56 mean-frame and 56 true-frame Horizons comparisons gave maximum errors of 2.667 and 3.056 seconds respectively, with no change in either set. The test corpus is pre-existing. No new astronomical observations were fitted or held out in this pass.

### Second-pass measurements

Median µs on arm64 macOS. Main is `c71bcc7e9572`. Previous is the rewrite at the beginning of this pass. The five implementations rotate through all timing slots in both directions for ten rounds over 512 dates. Native times are release-profile worker wall times excluding IPC. Background load varied, so compare columns within a row.

| Node | Query | Speed | Main JS | Previous JS | New JS | Previous native | New native |
|---|---|---|---:|---:|---:|---:|---:|
| 20 | Sun | off | 3.209 | 1.840 | 1.331 | 0.843 | 0.729 |
| 20 | Sun | on | 6.900 | 2.862 | 1.350 | 1.015 | 0.731 |
| 20 | Mercury | off | 5.228 | 1.836 | 1.382 | 0.830 | 0.735 |
| 20 | Mercury | on | 10.310 | 3.448 | 2.083 | 1.372 | 1.116 |
| 20 | Jupiter | off | 7.716 | 2.700 | 2.567 | 1.666 | 1.623 |
| 20 | Jupiter | on | 13.881 | 2.929 | 2.842 | 1.864 | 1.831 |
| 20 | Saturn | off | 8.352 | 2.816 | 2.685 | 1.752 | 1.715 |
| 20 | Saturn | on | 15.008 | 3.023 | 2.936 | 1.950 | 1.892 |
| 20 | Ten | off | 38.076 | 20.500 | 18.894 | 12.162 | 11.617 |
| 20 | Ten | on | 61.212 | 26.472 | 22.338 | 14.856 | 13.631 |
| 24 | Sun | off | 3.297 | 2.061 | 1.342 | 0.858 | 0.738 |
| 24 | Sun | on | 7.104 | 3.007 | 1.436 | 1.064 | 0.774 |
| 24 | Mercury | off | 5.289 | 2.120 | 1.488 | 0.859 | 0.785 |
| 24 | Mercury | on | 11.047 | 3.888 | 2.196 | 1.460 | 1.182 |
| 24 | Jupiter | off | 8.020 | 2.834 | 2.752 | 1.737 | 1.703 |
| 24 | Jupiter | on | 14.369 | 3.091 | 2.921 | 1.982 | 1.893 |
| 24 | Saturn | off | 8.591 | 2.955 | 2.775 | 1.835 | 1.822 |
| 24 | Saturn | on | 15.576 | 3.303 | 3.112 | 2.105 | 2.022 |
| 24 | Ten | off | 39.888 | 21.226 | 18.483 | 13.396 | 12.359 |
| 24 | Ten | on | 63.102 | 26.968 | 22.800 | 15.699 | 14.773 |

For twelve annual solar ingresses the public JS timings below use `findSignIngresses`. The two native workers use the twelve corresponding longitude levels. The native timings do not include JS object construction.

| Node | Main JS | Previous JS | New JS | Previous native | New native |
|---|---:|---:|---:|---:|---:|
| 20 | 1253.557 | 140.880 | 32.246 | 54.957 | 21.128 |
| 24 | 978.819 | 109.666 | 26.978 | 55.050 | 22.425 |

Cold package medians in ms, 20 fresh processes per lane. JS includes import and the first catalogue query. Native measures the first query alone. Node 24 showed substantial timing variation across runs. These results do not establish a cold-start win over main.

| Node | Speed | Main JS | Previous JS | New JS | Previous native | New native |
|---|---|---:|---:|---:|---:|---:|
| 20 | off | 7.518 | 10.307 | 10.883 | 0.521 | 0.491 |
| 20 | on | 7.743 | 10.442 | 10.784 | 0.519 | 0.483 |
| 24 | off | 6.510 | 8.873 | 9.009 | 0.511 | 0.502 |
| 24 | on | 10.253 | 14.591 | 12.478 | 0.657 | 0.615 |

The complete Ephemeris namespace fell from 232,215 to 230,239 minified bytes and from 168,442 to 166,546 gzip bytes. Events fell from 277,207 to 275,311 minified bytes and from 186,902 to 185,114 gzip bytes. The two imports share code and data. Main's narrower namespaces measured 24,623 and 34,636 gzip bytes respectively. The reader trial with explicit mutable counters saved another 31 gzip bytes on Ephemeris but did not improve startup consistently and exceeded an individual Events cap.

Across the existing 301 catalogue rows for 15 bodies, the largest longitude difference against Horizons was Uranus at 3.252″. Maximum longitude errors for Sun, Mercury, Jupiter and Saturn were 0.09212″, 0.28553″, 0.03566″ and 0.03727″ respectively, rounded up. Across 4,097 TT dates in 1800–2200 with speeds off and on, alternating nutation, the largest JS changes from the previous rewrite were 1.13 × 10⁻⁷″ longitude, 5.42 × 10⁻⁹″ latitude, 3.0 cm distance and 1.89 × 10⁻⁵″/day speed. No retrograde flag changed in this sample. The measured model error is much larger than the rounding changes.

### Reproduce the comparison

Use an untouched copy of the preceding rewrite dist and its two release workers. The scripts build main from Git. Run each Node major separately on the same host.

```sh
(cd formal && lake build)
uv run formal/check_harmonics.py
uv run formal/grid_oracle.py | cmp - ocaml/test/harmonic_accuracy/quadrant.ml
python3 formal/check_bounds.py
npm --prefix ocaml/js run build
dune runtest
uv run formal/check_bending.py
node ocaml/js/audit-kernel.mjs "$previous/dist"
node ocaml/js/audit-accuracy.mjs
node ocaml/js/bench-ephemeris.mjs --previous-js "$previous/dist/ephemeris.js" \
  --previous-native "$previous/ephemeris_bench.exe" --bodies Sun,Mercury,Jupiter,Saturn,Ten --paired
build="$PWD/.cache/bench-ephemeris-release"
dune build --profile release --build-dir "$build" ocaml/bench/longitude_bench.exe
node ocaml/js/bench-longitude.mjs "$previous/dist/events.js" "$previous/longitude_bench.exe" \
  "$build/default/ocaml/bench/longitude_bench.exe" --main-ingresses
node ocaml/js/bench-barycentric-startup.mjs "$previous/dist/ephemeris.js" --with-main --both-speeds \
  --native-workers "$previous/ephemeris_bench.exe" "$build/default/ocaml/bench/ephemeris_bench.exe"
```
