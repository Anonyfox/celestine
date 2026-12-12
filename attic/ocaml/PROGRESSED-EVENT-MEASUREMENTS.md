# Progressed event measurements

The measurements below precede the Neptune refit. The [updated ingress comparison](PROGRESSIONS.md#accuracy-in-symbolic-and-target-time) reports both Horizons reference conventions and secondary target time.

The exact JS baseline builds main from its Git object. It maps target UT
to symbolic TT, runs the existing sign, phase or aspect search, and maps each
hit back to target UT. A solar-arc body ingress is a Sun crossing shifted by
the natal body–Sun difference. The rewrite and native OCaml perform the same
queries through Events. Main sometimes includes extra display names and
coordinates. All timings include result consumption. The retrograde workload
with a supplied period excludes the initial period search on both sides.
Main recalculates both shadow crossings in that call, while the rewrite can
reuse the supplied shadow endpoints. The body lookup includes the search.

The following commands build the rewrite and run the measurements from the root.

```sh
npm --prefix ocaml/js run build
node ocaml/js/bench-progressed-events.mjs
```

Run it separately with each Node executable. Optional `--before DIR` adds
a saved previous rewrite dist directory to the bundle comparison and a paired
comparison of the existing progressed-aspect API. Each lane
has an independently calibrated batch size and the six measured rounds visit
all permutations of main JS, rewrite JS and the native worker. Native timing
is taken inside a persistent process. Counts are checked across all lanes,
and weighted by the number of calls per batch. JS and native also agree on
the checksum of symbolic epochs relative to birth, or on percent completion
for a supplied or looked-up retrograde period. The benchmark reports maximum
differences between main's exact composition and rewrite in target days.
Those differences include the effects of the ephemerides and their search routines.
Independent astronomical validation requires separate reference data.

## What the estimates omit

Two births, JD UT 2451545.0 (2000-01-01 noon) and 2447893.5 (1990-01-01
midnight), have different lunar longitudes. Each query begins one target
day after birth to exclude the birth conjunction and ends 85 target years
after birth. Each target year is 365.25 days. The three returns are contacts
with that particular birth's lunar longitude.

| Birth UT | Exact ages in target years | Main mean-motion estimate minus exact in target days |
| --- | --- | --- |
| 2000-01-01 | 27.291941, 54.641585, 82.016456 | +10.86, +0.64, −18.80 |
| 1990-01-01 | 27.261548, 54.620689, 82.050964 | +21.96, +8.27, −31.40 |

Main's `getMoonReturnAges()` gives ages 27.321662, 54.643324 and 81.964986
for both births. Both implementations count 37 lunar ingresses for the 2000
birth over 85 target years. Comparing matching sign entries, main's
`calculateMoonSignTransits` differs by up to 332.41 days of target time.
The timed main searches use the exact composition described above.

## Measured performance

Apple M5, arm64, native OCaml 5.4.1, main `c71bcc7e9572`. Times are median milliseconds per query. Native shows the two separate runs in Node 20 / Node 24 driver order. Each driver invokes the same native binary.

| Query | Hits | Main v20.20.2 | Rewrite v20.20.2 | Main v24.14.1 | Rewrite v24.14.1 | Native |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Secondary Moon returns, 2000 birth, 85 years | 3 | 0.512 | 0.178 | 0.534 | 0.193 | 0.136 / 0.149 |
| Secondary Moon returns, 1990 birth, 85 years | 3 | 0.499 | 0.182 | 0.475 | 0.192 | 0.142 / 0.156 |
| Secondary Mercury–Saturn sextiles, 90 years | 2 | 1.749 | 1.099 | 1.808 | 1.195 | 0.799 / 0.892 |
| Secondary Moon ingresses, 85 years | 37 | 0.945 | 0.831 | 1.015 | 0.956 | 0.652 / 0.788 |
| Secondary lunar phases, 85 years | 11 | 1.307 | 0.391 | 1.392 | 0.454 | 0.291 / 0.341 |
| Tertiary lunar phases, 8 years | 13 | 1.406 | 0.485 | 1.457 | 0.511 | 0.352 / 0.373 |
| Minor Mercury ingresses, 8 years | 6 | 2.902 | 0.250 | 3.121 | 0.289 | 0.134 / 0.161 |
| Solar-arc Mars ingresses, 85 years | 3 | 0.220 | 0.0337 | 0.243 | 0.0389 | 0.0214 / 0.0253 |
| Mercury progress, supplied period | 1 | 0.268 | 0.000102 | 0.281 | 0.000095 | 0.000028 / 0.000032 |
| Mercury progress, body lookup | 1 | 2.096 | 0.688 | 2.158 | 0.794 | 0.352 / 0.391 |

## Package cost

Neutral-platform esbuild ESM, minified bytes / gzip-9 bytes. A named import includes the supporting ephemeris data. The main Events namespace has a different feature set and does not include its separate retrograde namespace.

| Entry | Main | Previous rewrite | Current rewrite |
| --- | ---: | ---: | ---: |
| Full Events namespace | 81,555 / 34,636 | 179,623 / 113,414 | 184,813 / 115,481 |
| findProgressedAspectTimes | — | 157,200 / 104,001 | 158,589 / 104,773 |
| findLunarPhases | 11,640 / 5,605 | 153,567 / 102,442 | 30,103 / 14,674 |
| findProgressedSignIngresses | — | — | 156,010 / 104,179 |
| findProgressedLunarPhases | — | — | 33,067 / 15,839 |
| getRetrogradeProgress | 56,264 / 23,199 | — | 158,642 / 104,751 |

Before isolating the lunar phase evaluator from the planet catalog, the new progressed-phase import measured 154,848 minified / 103,514 gzip bytes.

## Previous rewrite comparison

A separate alternating microbenchmark calls the existing progressed-aspect API with the same prebuilt query and birth longitude for both packages. Times are median milliseconds per search.

| Query | Previous Node 20 | Current Node 20 | Previous Node 24 | Current Node 24 |
| --- | ---: | ---: | ---: | ---: |
| Moon returns | 0.193 | 0.165 | 0.222 | 0.167 |
| Mercury–Saturn sextiles | 1.140 | 1.086 | 1.231 | 1.181 |

V8 precise coverage of the moving Mercury–Saturn query counted 109 paired ephemeris evaluations on the previous rewrite. The first fixed-grid implementation needed 125. Probing just inside the stationary bracket when a secant rounds to its endpoint reduced the count to 107, including nine stationary refinement samples across two reversals. Neither the interval nor the two returned contacts changed.

## Ten-body ephemeris check

The Pluto coefficient update and lunar evaluator were measured on the Sun through Pluto over 512 dates from 1800 to 2200. Values below are median microseconds per ten-body query. Five implementations rotate through ten balanced timing rounds.

| Runtime | Include speeds | Main JS | Previous JS | Current JS | Previous native | Current native |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Node 20 | false | 46.105 | 34.845 | 36.172 | 23.857 | 23.856 |
| Node 20 | true | 76.653 | 44.483 | 47.081 | 28.731 | 29.730 |
| Node 24 | false | 46.876 | 36.004 | 35.808 | 25.155 | 25.731 |
| Node 24 | true | 77.634 | 46.285 | 48.609 | 30.569 | 31.145 |

For the paired comparison, run `node ocaml/js/bench-ephemeris.mjs --speed-comparison --previous-js PREVIOUS_DIST/ephemeris.js --previous-native PREVIOUS_EPHEMERIS_WORKER`. The two previous artifacts must come from the same revision.

## Review decisions and remaining limits

Packing the existing Meeus 47.A lunar coefficients with the other lunar
tables preserves all 60 rows and their evaluation order. The generator
reproduces the packed source byte for byte. The complete ephemeris import
is 150,271 minified / 102,051 gzip bytes, within its existing caps. An
off-tree experiment also packed Pluto's 43 harmonics and both correction
tables. It saved 349 gzip bytes on `atTT`, but raised the first J2000 Pluto
call from 281 to 398 µs on Node 24 and from 351 to 516 µs on Node 20.
The shipped model retains the literal Pluto coefficients.

The repository's Node 20 `npm run check` passed. The separate rewrite suite
on Node 20 and 24 passed its numerical and behavior tests. Its size checks
remain red. Full Events was already above budget before this batch.
The current full Time import also remains above its previous limit.
No thresholds were relaxed.

| Rewrite entry | Measured min / gzip bytes | Existing caps |
| --- | ---: | ---: |
| Time namespace | 17,506 / 6,960 | 8,536 / 3,742 |
| Events namespace | 184,813 / 115,481 | 172,095 / 110,337 |
| findStations | 148,441 / 101,119 | 146,462 / 100,468 |
| findAspectTimes | 157,147 / 104,121 | 156,177 / 103,583 |
| findAspectPasses | 159,595 / 105,168 | 158,656 / 104,670 |
| findProgressedAspectTimes | 158,589 / 104,773 | 157,263 / 104,037 |

The [accuracy review](PROGRESSIONS.md#accuracy-in-symbolic-and-target-time)
distinguishes solver agreement from the physical error against Horizons.

Changing only Pluto's coefficients in an isolated pair of builds, with the
same Moon implementation and 512 dates, cost 37.55→37.72 µs on Node 24 for
ten bodies with speeds, 40.19→39.90 µs on Node 20 and 25.71→25.72 µs of
native CPU time. Position-only results were 29.83→29.79, 31.10→30.72 and
19.76→19.78 µs respectively. This isolates the coefficient change from the
whole-batch timing differences above.
