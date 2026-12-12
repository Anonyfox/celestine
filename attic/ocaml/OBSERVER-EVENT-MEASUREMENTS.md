# Observer-event measurements

The benchmark searches from JD 2460310.5 TT at the Royal Observatory, Greenwich (51.4779° N, 0.0015° W, 46 m). One-day and 366-day windows share the same starting instant. The four workloads cover the solar upper limb, lunar upper limb, civil twilight and lunar upper/lower meridian passages.

## Initial horizon release timings

These original prototype and release comparisons precede the lunar accuracy change. The updated paired measurements appear below.

### Warm public queries

Times are medians in milliseconds per complete search. Each lane is separately calibrated to at least 20 ms per batch. Within each workload the lanes rotate through all timing slots in both directions. Each query validates event count and consumes the sum of all returned TT offsets. Native uses persistent release-profile OCaml 5.4.1 workers on the same Apple M5. The worker clock excludes IPC. The two native columns refer to the same executable profiles in independent measurements under each Node orchestrator.

Main has no rise/set, twilight or meridian-search API. The main measurement exposes its unmodified private local-eclipse sky function from a temporary source archive at `c71bcc7e9572`. That function evaluates both Sun and Moon even when the caller uses one. A two-hour sign scan and safeguarded scalar refinement turn the positions into event times. The preceding rewrite uses that same scan with its published single-body `observeBody`. These two controls apply to this ordinary-crossing site. Their scan does not implement tangent detection, polar states or shared endpoint semantics. The initial and final rewrite lanes use the real public event API, including its boundary handling.

| Node | Days | Search | Events | Main geometry + scan | Previous geometry + scan | Initial JS | Final JS | Initial native | Final native |
| --- | ---: | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 20 | 1 | Sun sunrise | 2 | 0.2035 | 0.0535 | 0.0360 | 0.0366 | 0.0185 | 0.0179 |
| 20 | 1 | Moon moonrise | 2 | 0.2677 | 0.1240 | 0.1200 | 0.1262 | 0.0751 | 0.0756 |
| 20 | 1 | Sun civil | 2 | 0.1791 | 0.0762 | 0.0364 | 0.0351 | 0.0193 | 0.0198 |
| 20 | 1 | Moon meridian | 2 | 0.2246 | 0.1900 | 0.0886 | 0.0892 | 0.0571 | 0.0563 |
| 20 | 366 | Sun sunrise | 732 | 102.0526 | 21.4958 | 11.0831 | 10.7959 | 5.5707 | 5.4473 |
| 20 | 366 | Moon moonrise | 707 | 95.9288 | 95.7213 | 42.3407 | 43.9547 | 28.0086 | 27.5260 |
| 20 | 366 | Sun civil | 732 | 83.0019 | 21.0193 | 9.8816 | 9.6804 | 5.1559 | 4.8945 |
| 20 | 366 | Moon meridian | 707 | 58.7647 | 54.6568 | 22.3855 | 22.2335 | 14.6298 | 14.7572 |
| 24 | 1 | Sun sunrise | 2 | 0.2277 | 0.0558 | 0.0381 | 0.0385 | 0.0206 | 0.0205 |
| 24 | 1 | Moon moonrise | 2 | 0.2992 | 0.1436 | 0.1295 | 0.1379 | 0.0871 | 0.0896 |
| 24 | 1 | Sun civil | 2 | 0.1382 | 0.0543 | 0.0296 | 0.0297 | 0.0162 | 0.0162 |
| 24 | 1 | Moon meridian | 2 | 0.1911 | 0.1532 | 0.0754 | 0.0751 | 0.0515 | 0.0511 |
| 24 | 366 | Sun sunrise | 732 | 78.5630 | 19.0914 | 9.3502 | 9.6585 | 5.1801 | 5.0095 |
| 24 | 366 | Moon moonrise | 707 | 74.9352 | 74.0551 | 36.3381 | 34.0266 | 24.3894 | 24.7815 |
| 24 | 366 | Sun civil | 732 | 85.2241 | 19.8204 | 9.3517 | 9.6778 | 5.3805 | 5.0713 |
| 24 | 366 | Moon meridian | 707 | 53.0379 | 49.0949 | 21.8235 | 21.1421 | 14.6725 | 14.5203 |

## Agreement of the annual searches

Maximum absolute TT differences in seconds after matching the complete ordered lists. This measures agreement between the implementations at this site. Independent accuracy fixtures are separate.

| Search | Events | Main geometry + scan vs final | Previous geometry + scan vs final |
| --- | ---: | ---: | ---: |
| Sun sunrise | 732 | 0.00004 | 0.00004 |
| Moon moonrise | 707 | 0.63069 | 0.00004 |
| Sun civil | 732 | 0.00004 | 0.00004 |
| Moon meridian | 707 | 0.48803 | 0.00004 |

## Independent accuracy

The Skyfield/DE440 fixture has 17 observing cases and 31 events. All directions, counts and initial above/below states agree. On ordinary crossings and passages the largest revised differences are 0.04104 seconds TT on a lunar passage and 0.01682 seconds UT1 at astronomical twilight. The Arctic solar grazing pair differs by up to 0.44844 seconds TT and the seasonal polar solar rise by 1.42981 seconds. The worst Arctic lunar grazing error fell from 212.51 to 28.48 seconds TT. Its signed altitude residual fell from −0.21828″ to +0.02860″. [Diagnosis and independent validation](LUNAR-ACCURACY.md)

A separate numerical search at five-minute cadence over two days in Greenwich exercises the complete 15-body physical catalog for a −6° altitude and both meridians. On Node 20 and 24 all 120 events have the same kind and differ by at most 0.00004 seconds from scalar refinement on the public observing trajectory. This checks event timing against the positions the library actually returns.

## First query in a fresh process

Each result uses 16 fresh processes per lane, with order alternated against the native lane. The JS import and query clocks run inside the child. The whole-process clock includes launch, checksum transport and exit. Native reports the first query after runtime initialization. Shared OS file caches may be warm. Each column gives its own median in milliseconds.

| Node | Search | JS import | JS first call | JS import + first | Native first call | JS whole process | Native whole process |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 20 | Sun sunrise | 6.177 | 1.903 | 8.072 | 0.023 | 28.339 | 2.411 |
| 20 | Moon moonrise | 6.139 | 3.583 | 9.714 | 0.118 | 35.079 | 2.639 |
| 20 | Sun civil | 6.110 | 1.827 | 7.932 | 0.021 | 28.227 | 2.441 |
| 20 | Moon meridian | 6.150 | 3.067 | 9.189 | 0.090 | 34.922 | 2.463 |
| 24 | Sun sunrise | 5.243 | 1.377 | 6.586 | 0.023 | 33.431 | 2.632 |
| 24 | Moon moonrise | 5.023 | 2.883 | 7.943 | 0.114 | 33.446 | 2.634 |
| 24 | Sun civil | 4.979 | 1.290 | 6.307 | 0.021 | 32.124 | 2.462 |
| 24 | Moon meridian | 5.047 | 2.546 | 7.659 | 0.092 | 33.086 | 2.530 |

## Consumer bundles

Actual public ESM entries bundled with esbuild for a neutral platform, in minified bytes and gzip-9 bytes (fflate). Main includes its existing event functions only. Named rows import from the same public Events entry.

| Build | Import | Minified | gzip-9 |
| --- | --- | ---: | ---: |
| main-c71bcc7e9572 | `*` | 81,555 | 34,636 |
| previous | `*` | 169,193 | 109,421 |
| previous | `findStations` | 135,285 | 95,427 |
| previous | `findAspectTimes` | 142,590 | 98,291 |
| previous | `findAspectPasses` | 145,265 | 99,467 |
| revised | `previous-exports` | 168,724 | 109,411 |
| revised | `*` | 173,294 | 111,155 |
| revised | `findStations` | 135,004 | 95,235 |
| revised | `findAspectTimes` | 141,542 | 97,967 |
| revised | `findAspectPasses` | 144,208 | 99,137 |
| revised | `findAltitudeCrossings` | 138,721 | 96,985 |
| revised | `findMeridianPassages` | 135,510 | 95,458 |

The original horizon release measured 173,308 minified / 111,158 gzip bytes, or 1,737 more gzip bytes than the preceding namespace. The revised full Events cap follows the new measurement of 173,294 / 111,155. The original-export and named-import caps remain independent.

## Lunar correction timings

The following paired runs use the preceding horizon release and the corrected lunar model on the same host. Each event row is the median of 12 balanced rounds in milliseconds per search. Main uses the ordinary-crossing control described above. All annual lunar runs returned the same 707 events.

| Node | Days | Search | Main + scan | Previous JS | Revised JS | Previous native | Revised native |
| --- | ---: | --- | ---: | ---: | ---: | ---: |
| 20 | 1 | Sun sunrise | 0.2995 | 0.0639 | 0.0533 | 0.0285 | 0.0263 |
| 20 | 1 | Moon moonrise | 0.4147 | 0.1892 | 0.2120 | 0.1236 | 0.1279 |
| 20 | 1 | Sun civil | 0.2177 | 0.0516 | 0.0481 | 0.0253 | 0.0256 |
| 20 | 1 | Moon meridian | 0.3657 | 0.1635 | 0.1392 | 0.0786 | 0.0979 |
| 20 | 366 | Sun sunrise | 134.4108 | 16.5198 | 17.9638 | 7.6694 | 7.6875 |
| 20 | 366 | Moon moonrise | 131.1423 | 60.9031 | 71.2218 | 38.6704 | 39.6969 |
| 20 | 366 | Sun civil | 137.9678 | 14.9620 | 15.2993 | 8.4659 | 8.2394 |
| 20 | 366 | Moon meridian | 106.5230 | 50.7286 | 46.1602 | 31.9225 | 30.2620 |
| 24 | 1 | Sun sunrise | 0.3460 | 0.0692 | 0.0646 | 0.0318 | 0.0302 |
| 24 | 1 | Moon moonrise | 0.4003 | 0.1857 | 0.2070 | 0.1339 | 0.1487 |
| 24 | 1 | Sun civil | 0.1711 | 0.0363 | 0.0382 | 0.0204 | 0.0206 |
| 24 | 1 | Moon meridian | 0.2529 | 0.0968 | 0.1103 | 0.0660 | 0.0732 |
| 24 | 366 | Sun sunrise | 90.9775 | 11.3884 | 11.3534 | 6.2149 | 6.1572 |
| 24 | 366 | Moon moonrise | 87.3320 | 40.8697 | 46.9655 | 28.4500 | 30.6444 |
| 24 | 366 | Sun civil | 94.3753 | 10.6571 | 10.9450 | 5.8476 | 5.7129 |
| 24 | 366 | Moon meridian | 64.6467 | 25.7204 | 29.1352 | 17.7596 | 19.4710 |

The ephemeris comparison rotates the main, preceding rewrite and revised implementations through ten balanced timing rounds. Values are median microseconds per public call over 512 dates. The native columns use the corresponding release-profile workers.

| Node | Query | Speed | Main JS | Previous JS | Revised JS | Previous native | Revised native |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: |
| 20 | Moon | false | 7.621 | 7.637 | 10.315 | 4.340 | 4.878 |
| 20 | Moon | true | 9.498 | 7.354 | 8.834 | 6.489 | 5.645 |
| 20 | Ten | false | 59.163 | 44.107 | 42.752 | 20.001 | 20.500 |
| 20 | Ten | true | 112.035 | 49.657 | 59.729 | 23.581 | 24.970 |
| 24 | Moon | false | 7.261 | 8.487 | 8.061 | 5.295 | 6.152 |
| 24 | Moon | true | 10.264 | 8.057 | 9.152 | 6.090 | 6.546 |
| 24 | Ten | false | 67.336 | 39.172 | 35.979 | 23.055 | 21.802 |
| 24 | Ten | true | 104.503 | 51.459 | 49.562 | 24.701 | 23.512 |

On the 366-day moonrise search the revised JS took 17% longer on Node 20 and 15% longer on Node 24. Both finished ahead of the main geometry control. The ten-body call with speeds also finished ahead of main on both majors. Against the preceding rewrite, its median was slower on Node 20 and faster on Node 24. Individual paired-round ratios varied across the run.

## Moonrise after profiling the lunar accuracy revision

The 366-day Greenwich query returns 707 upper-limb rises and sets. A Node 24 CPU profile over 40 searches put 967 of 1,121 samples in the lunar series evaluator and its phase rotation. In an instrumented native build, the previous search evaluated the full lunar altitude 7,311 times, including 4,378 evaluations during root refinement.

The lunar series now expresses phases in units of 1/1024 turn before entering its harmonic loops. One loop accumulates longitude and range from their Delaunay arguments, retaining every coefficient. Each root proposes a secant from its two latest samples and stays inside its sign bracket. A forced bisection every eight trials bounds progress on difficult roots. The revised scan uses 6,745 altitude evaluations, including 3,812 during refinement. Grid sampling and the grazing-contact checks are unchanged.

Median milliseconds per annual scan on Darwin arm64, 16 balanced rounds per Node version. Each runtime measured both archived rewrites alongside the candidate. Main at `c71bcc7e9572` supplies the topocentric geometry for a reference sign scan. Main has no public moonrise search. The native worker measures elapsed time inside the OCaml process.

| Runtime | Main geometry control | Rewrite before lunar accuracy fix | Rewrite with accuracy fix | Optimized rewrite |
| --- | ---: | ---: | ---: | ---: |
| Node 20.20.2 | 83.5814 | 39.5814 | 40.4445 | 36.7405 |
| Node 24.14.1 | 74.7850 | 35.4499 | 40.1808 | 28.4648 |
| Native, Node 20 run | — | 24.4300 | 26.7260 | 22.8865 |
| Native, Node 24 run | — | 24.0464 | 26.1495 | 22.9566 |

Every event kind, TT and UT matched the high-accuracy JS baseline exactly in both revised runtimes. On the independent DE440 confirmation set, geocentric direction RMS was 0.256434″ over 12,800 epochs. The worst Arctic grazing event remained 28.48088 seconds from the reference in TT, with a signed altitude residual of +0.02860″. The full Events import measured 173,269 minified bytes and 111,147 gzip bytes against caps of 173,294 and 111,155.

The ten-body call with speeds also improved in the paired benchmark. On Node 20 main, the high-accuracy baseline and the optimized rewrite took 72.782, 29.989 and 29.041 µs respectively. On Node 24 they took 69.829, 27.590 and 27.198 µs. Native medians went from 16.724 to 16.212 µs and from 16.033 to 15.800 µs in the two runs.

## Reproduce

Build and archive the complete published JS dist and release native worker at each revision before comparing. Run the measurement commands on each requested Node major. Use the same native worker for both majors. The initial prototype pair is optional for callers who have only the previous release and the finished implementation.

```sh
npm --prefix ocaml/js run build
dune build --profile release --build-dir "$PWD/.cache/bench-observer-release" ocaml/bench/observer_event_bench.exe
node ocaml/js/bench-observer-events.mjs warm PREVIOUS_DIST FINAL_DIST FINAL_WORKER INITIAL_DIST INITIAL_WORKER
node ocaml/js/bench-observer-events.mjs moonrise PRE_ACCURACY_DIST FINAL_DIST FINAL_WORKER ACCURATE_DIST ACCURATE_WORKER PRE_ACCURACY_DIST PRE_ACCURACY_WORKER
node ocaml/js/bench-observer-events.mjs cold PREVIOUS_DIST FINAL_DIST FINAL_WORKER
node ocaml/js/bench-observer-events.mjs size PREVIOUS_DIST FINAL_DIST
node ocaml/js/bench-observer-events.mjs accuracy PREVIOUS_DIST FINAL_DIST
node ocaml/js/bench-ephemeris.mjs --bodies Moon,Ten --paired \
  --current-js FINAL_DIST/ephemeris.js --current-native FINAL_EPHEMERIS_WORKER \
  --previous-js PREVIOUS_DIST/ephemeris.js --previous-native PREVIOUS_EPHEMERIS_WORKER
```
