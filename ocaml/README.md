# OCaml rewrite

[Observer events](HORIZON.md) covers rise, set, twilight and upper/lower meridian passages. [Measurements](OBSERVER-EVENT-MEASUREMENTS.md) include ordinary and grazing accuracy, cold start, annual searches and bundle sizes.

[Close approaches and lunar occultations](APPROACHES.md) covers apparent disk geometry, contact ownership, validation and search performance.

See the [Neptune accuracy audit](gen/neptune/README.md) and [ten-body timings](NEPTUNE-PERFORMANCE.md).

[Event intervals and civil days](INTERVALS.md) covers sign occupancy, rising signs, void-of-course Moon and IANA zone rules.

[Event search and transit timing](EVENTS.md) covers exact hits, orb windows, stations, shadow periods, and house ingresses.

[Natal charts](NATAL.md) covers the civil-time API, chart contents and measurements. [Transit snapshots](NATAL.md#transits-at-one-tt-instant) place moving bodies in natal houses and match them against natal planets, nodes and angles at one TT instant.

[Lower-level APIs and verification](FOUNDATIONS.md) covers Zodiac, explicit instants, observers, cusp widths and reusable aspect matching.

[Kernel ownership](OWNERSHIP.md) traces shared calculations from legacy callers to the rewrite and explains the boundary cases.

[The latest speed measurements](EPHEMERIS.md#harmonic-series-performance) compare main, the previous rewrite and the shared native/Melange harmonic evaluator.

[The ephemeris](EPHEMERIS.md) covers the unified TT API, fixture accuracy, package sizes and native and JavaScript timings.

[Houses](HOUSES.md) covers the seven cusp systems, polar conventions, accuracy and benchmarks.

[Aspects](ASPECTS.md) covers pair matching, all seven patterns, caller policies, accuracy and benchmarks.

The time module builds as native `Celestine.Time` and as the private npm preview
`celestine/time` (ESM, CommonJS, TypeScript). It covers calendar and Julian
dates, Julian centuries, ΔT, Greenwich and local sidereal time, validation,
formatting and constants. Dates are numbers in the JavaScript runtime.

```ocaml
let open Celestine.Time in
let ut = julian_date ~year:2026 ~month:12 ~day:8 () in
let tt = to_tt ut in
greenwich_mean_sidereal_time ut, jd_of_tt tt
```

```ts
import { julianDate, toTT, asTT, toUT, greenwichMeanSiderealTime } from 'celestine/time';
const ut = julianDate(2026, 12, 8);
const tt = toTT(ut);
const rotation = greenwichMeanSiderealTime(ut);
const externalUT = toUT(asTT(2451545)); // external JD already known to be TT
```

Civil calendar input accepts a timezone offset in hours east of UT, fractional
seconds and hours beyond 24. Calendar conversion uses the Julian calendar through
1582-10-04 and Gregorian from 1582-10-15. An offset or elapsed hour crosses this
boundary in continuous days. The leap-year and month-length validation helpers
use the legacy Gregorian rules. Sidereal rotation takes UT. ΔT is TT minus UT
in seconds. The older month-based conversion helpers use the middle of the
specified month. The JD-based conversions use the supplied instant.

## Build and verify

From the repository root with OCaml, Dune and Melange on PATH:

```sh
opam install . --deps-only
npm ci
dune build @install @runtest
npm --prefix ocaml/js test
npm run check
npm --prefix ocaml/js run bench
```

The preview builds the native fixture reader once before starting parallel tests.
It exercises the existing time suites against its ESM package, checks ESM and
CommonJS types, and enforces minified and gzip-9 sizes for actual consumer imports.

## Numerical checks

The [civil calendar proof and measurements](../formal/Calendar.md) derive the
forward and inverse day-count formulas and check them against both runtimes.

- The full-precision IAU 1982 sidereal expression uses the UT1 fraction of a
  day and accumulated drift in turns. On the 208 committed ERFA meridian
  references (1900–2100), the maximum angular residual fell from 0.000504″
  to 0.000000029″. This measures agreement with the reference model.
  [ERFA GMST82](https://github.com/liberfa/erfa/blob/master/src/gmst82.c)
- Dune decodes the observed ΔT knots into immutable lookup data at build time.
  The native and generated implementations still match the TypeScript result
  exactly on all 1,015 USNO rows used by the accuracy gate. Interpolation and
  extrapolation retain their existing fixture limits.
- Civil conversion now combines the fractional day with an integer Julian day
  at noon. A 1 ns offset at JD zero survives the round trip. Calendar decoding
  and midnight sidereal time use the signed day fraction to classify dates
  immediately adjacent to midnight.

## Size and speed

Minified, tree-shaken ESM imports on arm64 macOS, using the repository's esbuild
and fflate versions. The first column is the rewrite before this optimization.

| Consumer import | Previous min / gzip bytes | Current min / gzip bytes |
| --- | ---: | ---: |
| Entire time module | 13,171 / 5,434 | 7,679 / 3,323 |
| Calendar to JD | 3,401 / 1,494 | 448 / 311 |
| Greenwich mean sidereal time | 3,210 / 1,398 | 255 / 205 |
| ΔT at UT | 4,308 / 1,878 | 2,630 / 1,000 |
| Calendar validation | 8,474 / 3,283 | 1,295 / 703 |

Run `dune exec ocaml/bench/time_bench.exe` for native CPU-time medians and
`npm --prefix ocaml/js run bench` for paired JS timings against the built
TypeScript library. An optional path to a saved ESM build makes it the comparison
baseline. JavaScript timings use 1,024 varying inputs, warmed and calibrated
batches, and 16 pairs with balanced execution order. The script prints median
ns/op, median within-pair ratio, and the middle half of the ratios. Timing
comparisons are local measurements. The byte budgets are deterministic.

Measured 2026-12-08 on arm64 macOS, with OCaml 5.4.1 and Melange 6.0.1.
Ratios below one indicate a faster preview.

| Workload | vs TypeScript, Node 20.20.2 | vs TypeScript, Node 24.14.1 | vs previous rewrite, Node 24.14.1 |
| --- | ---: | ---: | ---: |
| Calendar to UT JD | 0.827 | 0.805 | 0.989 |
| UT JD to calendar | 0.835 | 0.839 | 1.027 |
| Greenwich sidereal time | 0.251 | 0.269 | 0.309 |
| Historical month-based ΔT | 0.636 | 0.648 | 0.846 |
| ΔT at UT | 0.555 | 0.732 | 0.876 |
| UT to TT | 0.579 | 0.782 | 0.885 |
| TT to UT | 0.459 | 0.608 | 0.894 |
| Civil input to TT and rotation | 0.452 | 0.521 | 0.494 |

On native OCaml, two runs per executable in before/after/after/before order
gave the following CPU times (mean of the two run medians).

| Workload | Previous ns/op | Current ns/op |
| --- | ---: | ---: |
| Calendar to UT JD | 10.77 | 11.21 |
| UT JD to calendar | 21.94 | 23.07 |
| Greenwich sidereal time | 22.66 | 5.76 |
| ΔT at UT | 10.45 | 9.41 |
| UT to TT | 13.32 | 12.00 |
| TT to UT | 32.06 | 28.18 |

### Calendar validation

Run the comparison from the repository root with Node 20 and 24 installed:

```sh
NODE20=/path/to/node20 NODE24=/path/to/node24 npm --prefix ocaml/js run bench:validation
```

The driver builds the local `main` SHA in a temporary directory. Node 20 and
24 run each public validator in its own warmed process. Native OCaml runs
alongside them as a third, persistent worker. Each participant calibrates to at least 20 ms per batch. Eighteen rounds rotate
through all six execution orders three times. The classification comparison
alternates its two participants. Every worker consumes the same 1,024 dates
per workload. Native results include elapsed time, process CPU time and allocated
bytes per call. The benchmarks exercise three different consumers.

- **Classify** returns an integer mask identifying every failure. The experimental
  classifier lives under `ocaml/bench/classifier`. JS adds the three integer-field
  checks required by its input types. Main has no equivalent entry point.
- **Length** calls each public validator and sums all diagnostic lengths.
- **Characters** calls the same validator and sums every character code.
  All messages in these workloads are ASCII, so both runtimes consume the same
  characters. JS can defer copying concatenated strings in the length workload.

#### Choosing the collector

The candidate classified into a typed issue set before rendering. Native OCaml
counted the bits, allocated an exact-size result array and filled it in
diagnostic order. With the **same numeric formatter** and four simultaneous
errors, two runs in visitor/mask/mask/visitor order measured 66.49 and 69.91
ns/call for the visitor, and 93.93 and 95.07 for the mask. Allocation fell from
320 to 288 bytes/call. On valid input the mask improved from roughly 7.6 to
6.8 ns and eliminated the visitor's 16-byte allocation. On single invalid
seconds it took 54 ns against 29–30 ns.

On generated JS, the direct bit-test version of the mask took 17% longer on
Node 20 and 15% longer on Node 24 for the four-error length workload (paired
medians against the previous rewrite visitor). It also increased the complete
time import from 3,323 to 3,366 gzip bytes. The shipping implementation keeps
the one-pass visitor. The classifier remains available for the isolated timing.

Both backends call the same ordinary OCaml function, `Calendar_validation.iter_fields`.
It visits failures in diagnostic order. The JS binding appends messages to its result
array. Native `Calendar_diagnostics` handles number formatting and constructs the
result array. Replacing the short array literals with `Array.of_list (List.rev errors)`
raised the four-error workload from 320 to 456 allocated bytes per call and took
40% longer in a paired native run. Keeping the literals, the cleanup measured
65.1 → 67.8 ns for the four-error length consumer and 172.2 → 173.9 ns for the
character consumer. Both generated JS package formats were byte-identical.

#### Numeric text

Native integer formatting originally spent much of its sampled time inside
libc integer formatting and copying. Writing integers into a private byte
buffer reduced a matched four-error run from 345 to 85 ns/call. The formatter
now uses the same approach for exact hundredths below one million in magnitude.
It verifies reconstruction before taking that path. For example, the next float
above 15 must print as `15.000000000000002`, even though it rounds to 1,500 cents.

For other finite values, the native formatter finds the shortest round-tripping
decimal and applies ECMAScript's fixed/scientific thresholds. Shortness,
round-tripping and choosing the closest decimal all matter, including at a
power of two where the lower and upper rounding intervals can differ. [ECMAScript number-to-string rules](https://tc39.es/ecma262/multipage/ecmascript-data-types-and-values.html#sec-numeric-types-number-tostring)

The cross-runtime test checks 16,420 inputs, including adjacent binary64 values
around every representable power of two, decimal exponent boundaries, and
8,192 seeded bit patterns. On this corpus, the old native formatter produced
15,723 diagnostic-text mismatches against JS. The current formatter produced
zero. The corpus deliberately emphasizes hard-to-print inputs.

On four varying fractional errors, a before/after/after/before native run gave
660.81 / 149.17 / 146.19 / 651.69 ns per call. Allocation fell from 812.39 to
403.86 bytes per call. The general conversion is exercised separately by
`longDecimal` (1,024 distinct negative multiples of π). The production JS
validator uses the engine's number formatting.

#### Measurements

Measured on arm64 macOS against main `c71bcc7e9572`, with Node 20.20.2, Node 24.14.1 and native OCaml 5.4.1. Timings are median ns/call. Each native column comes from the same rounds as the Node column immediately before it. These are local measurements.

**Classification alone**

| Workload | Rewrite JS 20 | Native wall / CPU | Rewrite JS 24 | Native wall / CPU | Native B/call |
| --- | ---: | ---: | ---: | ---: | ---: |
| Valid | 12.28 | 6.54 / 6.42 | 7.07 | 5.92 / 5.78 | 0.00 |
| Invalid second | 11.16 | 7.33 / 7.23 | 7.25 | 6.20 / 6.19 | 0.00 |
| Invalid month or day | 13.15 | 7.27 / 7.24 | 10.27 | 6.64 / 6.61 | 0.00 |
| Four boundary errors | 5.68 | 5.65 / 5.54 | 5.13 | 5.64 / 5.63 | 0.00 |
| Four varying fractional errors | 7.07 | 5.97 / 5.92 | 5.21 | 5.82 / 5.80 | 0.00 |
| One long decimal | 9.43 | 6.38 / 6.32 | 6.99 | 6.20 / 6.19 | 0.00 |

**Public diagnostics, read lengths**

| Workload | Main / rewrite JS 20 | Native wall / CPU | Main / rewrite JS 24 | Native wall / CPU | Native B/call |
| --- | ---: | ---: | ---: | ---: | ---: |
| Valid | 19.53 / 11.55 | 8.20 / 8.19 | 15.83 / 10.14 | 9.26 / 9.15 | 16.00 |
| Invalid second | 37.63 / 23.46 | 31.02 / 30.84 | 27.22 / 20.60 | 34.52 / 33.94 | 130.66 |
| Invalid month or day | 39.85 / 28.45 | 74.32 / 73.80 | 33.40 / 34.71 | 94.67 / 92.04 | 216.00 |
| Four boundary errors | 51.17 / 33.04 | 69.24 / 68.39 | 29.45 / 28.60 | 82.65 / 81.14 | 320.00 |
| Four varying fractional errors | 217.78 / 196.64 | 115.12 / 114.85 | 155.79 / 162.38 | 133.56 / 133.05 | 403.86 |
| One long decimal | 90.04 / 77.45 | 1022.56 / 1004.70 | 77.58 / 75.54 | 1080.72 / 1075.18 | 1713.73 |

**Public diagnostics, read every character**

| Workload | Main / rewrite JS 20 | Native wall / CPU | Main / rewrite JS 24 | Native wall / CPU | Native B/call |
| --- | ---: | ---: | ---: | ---: | ---: |
| Valid | 19.69 / 11.72 | 8.09 / 8.06 | 14.64 / 9.33 | 8.17 / 8.09 | 16.00 |
| Invalid second | 107.39 / 103.53 | 54.32 / 54.10 | 116.55 / 106.38 | 57.35 / 56.19 | 130.66 |
| Invalid month or day | 117.89 / 120.92 | 94.56 / 94.31 | 144.61 / 134.87 | 111.51 / 109.86 | 216.00 |
| Four boundary errors | 363.53 / 322.02 | 161.79 / 160.89 | 483.09 / 410.42 | 211.04 / 202.34 | 320.00 |
| Four varying fractional errors | 602.21 / 599.05 | 230.72 / 229.71 | 919.27 / 942.96 | 406.80 / 363.21 | 403.86 |
| One long decimal | 191.27 / 177.01 | 1092.15 / 1086.41 | 392.36 / 396.55 | 2143.28 / 1929.93 | 1713.73 |

On Node 24 the paired rewrite/main ratios for reading lengths were 0.634, 0.756, 0.992, 0.950, 1.040, 0.965 in table order. For reading every character they were 0.645, 0.919, 0.946, 0.829, 1.088, 1.006. The driver prints the middle half of each ratio distribution.

To sample the same workload after building the preview, run the following from
the repository root on macOS. Substitute `multipleWide` to profile fractional
diagnostics. The native profiling run also reports allocated bytes per call.

```sh
npm --prefix ocaml/js run build
dune build ocaml/bench/validation_bench.exe
node --cpu-prof --cpu-prof-dir=/tmp ocaml/js/profile-validation.mjs multiple
node ocaml/js/profile-validation.mjs multiple --rows > /tmp/celestine-validation.tsv
_build/default/ocaml/bench/validation_bench.exe --profile < /tmp/celestine-validation.tsv &
pid=$!
sample "$pid" 2 1 -file /tmp/celestine-validation.sample
wait "$pid"
```

All three implementations matched the expected result and every diagnostic in
order for the 6,144 workload rows. Over a separate Gregorian cycle (1600–1999),
each accepted exactly 146,097 of 158,400 candidates, with zero wrong decisions.
The cycle exercises day 0 through 32 of every month. The JavaScript oracle uses
UTC month lengths and the native test derives them independently from consecutive
month-start Julian dates.

On ten additional malformed inputs, main JS accepted all ten and rewrite JS
rejected all ten: fractional or NaN year, month and day, plus NaN hour, minute,
second and timezone. Native OCaml excludes the first six through its integer
calendar fields and rejects the remaining four at runtime.

[Progressed charts and exact timing](PROGRESSIONS.md) covers method conventions, independent fixtures and benchmarks.

[Progressed event accuracy, speed and bundle measurements](PROGRESSED-EVENT-MEASUREMENTS.md)
