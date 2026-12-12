# Earth observer and standalone Neptune performance

This archived comparison covers the first Earth observer optimization. The [subsequent full-catalog comparison](OBSERVATION-PERFORMANCE.md) includes the newer Neptune model and package layout.

Main JS is built from Git object `c71bcc7e9572`. “Previous” is the rewrite with the corrected Neptune-centre position immediately before the Earth observer changes. “Historical” is the older, less accurate Neptune series used before that correction. All three are timed against the final implementation on the same Apple M5, arm64 macOS and native OCaml 5.4.1.

Warm ten-body calls improved over the preceding rewrite on both Node majors. The paired medians improved by 13–15% for positions and 9% with speeds in JS, and by 16–18% and 11–13% respectively in native OCaml. The older standalone Neptune series is still faster than the corrected model. The first 21-body query including ESM import is faster than the previous rewrite on both Node majors and speed settings. Main still wins this cold comparison, by 1.57–1.78 ms on Node 24 and 3.40–3.94 ms on Node 20.

## Warm queries

Median microseconds per query on Node 20.20.2 and 24.14.1. Ten bodies means Sun through Pluto. Each query consumes longitude, latitude, distance, longitude speed and the retrograde flag for every returned point. The input corpus is 512 evenly spaced TT dates from 1800 through 2200, in the default mean ecliptic/equinox frame of date. All seven implementations rotate through all seven timing slots in both directions. Each lane is individually calibrated to a target of at least 20 ms per batch, in whole passes over the 512 dates. Every batch checks its result against the corresponding JS model, including the native workers. Native timings are inside persistent workers, excluding IPC. Absolute times vary with background activity on the shared machine. Interpret differences using the paired runs on each Node major.

| Node | Query | Speeds | Main JS | Historical JS | Previous JS | Final JS | Historical native | Previous native | Final native |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 20 | Neptune | false | 6.547 | 2.041 | 4.473 | 3.321 | 1.013 | 3.930 | 2.541 |
| 20 | Neptune | true | 14.124 | 3.527 | 5.094 | 3.861 | 1.857 | 4.639 | 3.330 |
| 20 | Ten | false | 46.800 | 35.467 | 31.414 | 26.845 | 24.721 | 22.478 | 17.959 |
| 20 | Ten | true | 73.808 | 45.479 | 37.453 | 34.030 | 29.279 | 26.741 | 22.865 |
| 24 | Neptune | false | 5.979 | 1.906 | 4.311 | 3.206 | 1.033 | 4.083 | 2.760 |
| 24 | Neptune | true | 13.196 | 3.411 | 4.278 | 3.831 | 1.750 | 4.412 | 3.288 |
| 24 | Ten | false | 56.049 | 45.626 | 41.307 | 33.866 | 30.978 | 31.810 | 24.406 |
| 24 | Ten | true | 88.056 | 53.915 | 45.382 | 42.942 | 35.911 | 32.061 | 30.776 |

### Paired change against the previous rewrite

Each cell shows the median final/previous ratio and the number of faster rounds out of 14. A ratio below 1 means a faster final query. Both modes use the full public position result.

| Node | Query | JS off | JS on | Native off | Native on |
| --- | --- | ---: | ---: | ---: | ---: |
| 20 | Neptune | 0.742 (14/14) | 0.773 (13/14) | 0.681 (13/14) | 0.730 (13/14) |
| 20 | Ten | 0.868 (14/14) | 0.912 (11/14) | 0.838 (14/14) | 0.866 (13/14) |
| 24 | Neptune | 0.804 (13/14) | 0.858 (11/14) | 0.677 (13/14) | 0.765 (13/14) |
| 24 | Ten | 0.853 (13/14) | 0.914 (11/14) | 0.817 (13/14) | 0.890 (10/14) |

## Cold import and first call

The full catalog queries all 21 bodies at J2000 TT, including nodes, lunar points, and minor bodies. Standalone Neptune is a diagnostic using the same public ephemeris entry. Every observation uses a fresh process. Main and both rewrite packages interleave across timing slots. The operating system file cache may be warm. The JS worker times the ESM import and the first call inside the process. Native workers time the first call after runtime startup. Whole-process medians include process launch, IPC, serializing the checksum, and exit. Native has no directly comparable JS import measurement. Each column gives its own median in milliseconds.

The first table uses the shipped module graph as Node loads it. The second uses equivalent browser-neutral minified consumer bundles running on the same Node executables. The latter compares bundling and parsing; it does not measure network transfer or a browser engine. Each package lane is sampled 20 times and each neutral bundle lane 18 times per query and speed mode.

### Published ESM

| Node | Query | Build | Import (off / on) | First call (off / on) | Import + first (off / on) | Whole process (off / on) |
| --- | --- | --- | ---: | ---: | ---: | ---: |
| 20 | Catalog | main JS | 8.245 / 8.927 | 2.121 / 2.612 | 10.383 / 11.805 | 40.444 / 42.380 |
| 20 | Catalog | previous JS | 7.136 / 7.575 | 8.270 / 8.816 | 15.626 / 16.334 | 47.010 / 47.535 |
| 20 | Catalog | final JS | 5.840 / 6.525 | 7.604 / 8.999 | 13.783 / 15.745 | 43.963 / 47.616 |
| 20 | Catalog | previous native | — | 1.229 / 1.320 | — | 4.719 / 5.156 |
| 20 | Catalog | final native | — | 0.629 / 0.692 | — | 3.999 / 4.415 |
| 20 | Neptune | main JS | 9.508 / 10.494 | 0.373 / 0.524 | 10.020 / 11.012 | 44.998 / 45.516 |
| 20 | Neptune | previous JS | 8.891 / 9.192 | 3.129 / 2.962 | 11.690 / 11.895 | 45.331 / 49.377 |
| 20 | Neptune | final JS | 7.817 / 7.240 | 3.057 / 3.016 | 10.960 / 10.231 | 47.656 / 44.265 |
| 20 | Neptune | previous native | — | 0.245 / 0.240 | — | 4.194 / 4.122 |
| 20 | Neptune | final native | — | 0.144 / 0.145 | — | 4.334 / 4.225 |
| 24 | Catalog | main JS | 5.186 / 5.191 | 1.185 / 1.483 | 6.370 / 6.696 | 32.510 / 33.188 |
| 24 | Catalog | previous JS | 4.072 / 4.189 | 4.651 / 4.940 | 8.719 / 9.110 | 35.172 / 35.775 |
| 24 | Catalog | final JS | 3.253 / 3.457 | 4.705 / 4.962 | 7.938 / 8.472 | 33.619 / 36.473 |
| 24 | Catalog | previous native | — | 0.920 / 0.960 | — | 3.467 / 3.497 |
| 24 | Catalog | final native | — | 0.485 / 0.484 | — | 3.016 / 3.072 |
| 24 | Neptune | main JS | 5.516 / 9.530 | 0.279 / 0.544 | 5.789 / 10.094 | 33.848 / 58.537 |
| 24 | Neptune | previous JS | 4.333 / 6.643 | 1.622 / 2.505 | 5.916 / 9.151 | 32.997 / 50.423 |
| 24 | Neptune | final JS | 3.438 / 5.441 | 1.847 / 3.079 | 5.371 / 9.446 | 33.519 / 51.347 |
| 24 | Neptune | previous native | — | 0.175 / 0.275 | — | 2.797 / 4.473 |
| 24 | Neptune | final native | — | 0.105 / 0.157 | — | 2.687 / 4.215 |

### Neutral consumer bundles

| Node | Query | Build | Import (off / on) | First call (off / on) | Import + first (off / on) | Whole process (off / on) |
| --- | --- | --- | ---: | ---: | ---: | ---: |
| 20 | Catalog | main JS | 1.136 / 1.254 | 1.561 / 2.065 | 2.710 / 3.311 | 25.193 / 29.050 |
| 20 | Catalog | previous JS | 1.494 / 1.602 | 6.120 / 6.934 | 7.627 / 8.606 | 30.654 / 34.552 |
| 20 | Catalog | final JS | 1.514 / 1.698 | 5.703 / 6.703 | 7.250 / 8.461 | 30.011 / 35.625 |
| 20 | Neptune | main JS | 0.693 / 1.008 | 0.265 / 0.490 | 0.971 / 1.538 | 29.995 / 34.509 |
| 20 | Neptune | previous JS | 1.541 / 1.972 | 2.269 / 3.207 | 3.831 / 5.346 | 29.550 / 39.706 |
| 20 | Neptune | final JS | 1.647 / 2.065 | 2.268 / 2.924 | 3.987 / 5.095 | 30.104 / 38.574 |
| 24 | Catalog | main JS | 0.822 / 0.850 | 1.076 / 1.584 | 1.897 / 2.431 | 27.713 / 28.799 |
| 24 | Catalog | previous JS | 1.123 / 1.162 | 4.715 / 4.894 | 5.828 / 6.034 | 31.685 / 33.463 |
| 24 | Catalog | final JS | 1.186 / 1.227 | 4.398 / 4.709 | 5.577 / 5.921 | 31.539 / 32.325 |
| 24 | Neptune | main JS | 0.397 / 0.441 | 0.217 / 0.335 | 0.614 / 0.773 | 29.609 / 30.552 |
| 24 | Neptune | previous JS | 1.235 / 1.297 | 1.558 / 1.822 | 2.753 / 3.038 | 32.575 / 35.035 |
| 24 | Neptune | final JS | 1.201 / 1.427 | 1.427 / 1.990 | 2.596 / 3.543 | 30.845 / 35.978 |

### Module graph and size

The installed graph counts source bytes returned by Node’s loader for the ephemeris import in a separate diagnostic process. The timing workers run without loader instrumentation. The neutral bundle rows report minified and gzip-9 bytes with fflate. Catalog bundles expose the enumeration and full catalog call. The Neptune consumer uses the existing named function from the same package entry.

| Build | Installed modules | Source bytes | Catalog min | Catalog gzip | Neptune min | Neptune gzip |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| main | 25 | 118003 | 51944 | 21093 | 8535 | 4096 |
| previous | 11 | 257080 | 131202 | 93264 | 130042 | 92703 |
| final | 9 | 226481 | 130479 | 93010 | 129319 | 92449 |

## Native allocation

Steady-state allocated bytes per query, measured from cumulative GC counters in separate runs after identical warmups. The count includes short-lived objects. Both Fourier lanes reuse distinct local float-only result records across polynomial orders. Building the returned vectors directly from coordinates gives both compilers a chance to keep the nine Horner accumulators unboxed.

| Query | Speeds | Previous | Final | Difference |
| --- | --- | ---: | ---: | ---: |
| Neptune | false | 9,616 | 9,088 | -528 |
| Neptune | true | 11,344 | 11,168 | -176 |
| Ten | false | 60,563 | 59,003 | -1,560 |
| Ten | true | 72,726 | 72,646 | -80 |

## Accuracy of the optimized observer

The independent retained-Fourier reference differentiates the complete Earth, Venus, Mars and Saturn states at 2,064 epochs. Across those 8,256 states, the largest difference in one Earth position coordinate was 2.22 cm. The largest differences in one Earth velocity or acceleration coordinate were 8.74e−15 AU/day and 3.78e−16 AU/day². The maximum position-coordinate difference across the four models was 2.82 cm for Mars. These figures measure the approximation against the retained analytical series. Horizons fixtures separately measure the complete public ephemeris against the astronomical reference. A further 5,216 band comparisons include checking that omitting acceleration preserves position and velocity bit for bit. [Whole-state audit](js/barycentric-state.test.mjs) · [Band audit](test/barycentric_accuracy/accuracy.ml)

## Browser footprint and model choice

The complete published ephemeris namespace measures 138,305 minified bytes and
96,378 gzip bytes, down from 139,035 and 96,628. These limits are enforced on
the neutral consumer build. The smaller catalog consumer in the table above
imports only the full-catalog call and its enumeration. Full Events fell from
109,720 to 109,595 gzip bytes.

The selected evaluator keeps all retained VSOP87E terms. It evaluates one
Chebyshev basis and its derivatives for all three coordinates. Position-only
observations still use Earth velocity for stellar aberration. The speed option
also requests observer acceleration. The four Fourier models share a frequency
dictionary, and packing that dictionary is lossless.

A local experiment replaced many harmonics with date-indexed polynomial
coefficients. The version retaining 53 direct harmonics added about 60 KB gzip
in generated coefficients. It beat the historical JS standalone time in the
trial, while import plus first catalog stayed around 9.5 ms in both lanes.
The selected implementation uses the compact Fourier representation. Its
first JS catalog computation still takes about 4.7–5.0 ms on Node 24. Most of
the measured Node 24 cold improvement comes from loading fewer module bytes.
The first native computation fell from 0.92–0.96 ms to 0.48–0.49 ms.

At the slow 2093 Neptune ingress a fresh Horizons LT+S query places the new
root 2.401 symbolic seconds early (14.61 secondary target minutes). The
observer-based convention puts it 98.772 symbolic seconds late, as in the
previous rewrite. [Reference conventions and reproduction](gen/neptune/README.md).

## Reproduce the comparison

Build and save each complete JS package and native worker before changing the kernel. The historical ten-body worker is the original pre-Neptune binary. For the historical standalone lane, the updated harness is linked against the archived OCaml library containing the old Neptune series. We checked all five returned fields against the historical JS build on every one of the 512 dates, with and without speeds. All retrograde flags agreed. The maximum discrepancies were 1.6e−13° in position, 8.6e−14 AU in distance and 1.0e−10°/day in speed.

```sh
node ocaml/js/bench-ephemeris.mjs --bodies Neptune --paired \
  --current-js FINAL_DIST/ephemeris.js --current-native FINAL_WORKER \
  --previous-js PREVIOUS_DIST/ephemeris.js --previous-native PREVIOUS_WORKER \
  --historical-js HISTORICAL_DIST/ephemeris.js --historical-native HISTORICAL_NEPTUNE_WORKER
node ocaml/js/bench-barycentric-startup.mjs PREVIOUS_DIST/ephemeris.js \
  --current-js FINAL_DIST/ephemeris.js --with-main --both-speeds --cold-bodies Catalog,Neptune \
  --native-workers PREVIOUS_WORKER FINAL_WORKER
```

Repeat the warm command with `--bodies Ten` and the archived ten-body worker. Run both commands with each Node executable. Add `--neutral` to the cold command to benchmark the neutral consumer bundles and print source-graph and compressed sizes. The `paired` lines show the median within-round final/comparator ratio and the number of rounds the final lane completed faster.
