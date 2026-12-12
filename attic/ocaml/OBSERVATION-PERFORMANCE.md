# Full-catalog and standalone Neptune performance

Main JS is built from Git object `c71bcc7e9572`. “Previous” is the rewrite after the preceding Earth observer optimization. “Historical” is the older, less accurate Neptune series used before that correction. All three are timed against the final implementation on the same Apple M5, arm64 macOS and native OCaml 5.4.1.

Warm catalog queries improved over the preceding rewrite on both Node majors. For standalone Neptune with speeds, the corrected model also beats the historical approximation in JS. The historical position-only call remains faster. Separately, the installed ephemeris now loads four ESM files instead of nine. Its first 21-body query including import costs 0.23–0.46 ms more than main on Node 24 and 1.02–1.07 ms more on Node 20. The neutral bundled comparison below shows the remaining first-query cost once file-count differences disappear.

## Warm queries

Median microseconds per query on Node 20.20.2 and 24.14.1. Ten bodies means Sun through Pluto. Each query consumes longitude, latitude, distance, longitude speed and the retrograde flag for every returned point. The input corpus is 512 evenly spaced TT dates from 1800 through 2200, in the default mean ecliptic/equinox frame of date. All seven implementations rotate through all seven timing slots in both directions. Each lane is individually calibrated to a target of at least 20 ms per batch, in whole passes over the 512 dates. Every batch checks its result against the corresponding JS model, including the native workers. Native timings are inside persistent workers, excluding IPC. Absolute times vary with background activity on the shared machine. Interpret differences using the paired runs on each Node major.

| Node | Query | Speeds | Main JS | Historical JS | Previous JS | Final JS | Historical native | Previous native | Final native |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 20 | Neptune | false | 6.107 | 1.844 | 3.175 | 2.246 | 0.932 | 2.401 | 2.139 |
| 20 | Neptune | true | 12.195 | 3.115 | 3.417 | 2.478 | 1.656 | 2.882 | 2.442 |
| 20 | Ten | false | 45.937 | 35.524 | 27.514 | 24.168 | 24.304 | 18.786 | 17.828 |
| 20 | Ten | true | 74.997 | 46.725 | 34.093 | 30.152 | 29.001 | 22.886 | 20.784 |
| 20 | Catalog | false | 50.225 | 41.262 | 31.951 | 28.964 | 27.487 | 21.674 | 21.197 |
| 20 | Catalog | true | 83.772 | 57.159 | 46.151 | 40.035 | 35.492 | 30.131 | 27.929 |
| 24 | Neptune | false | 6.179 | 2.001 | 3.143 | 2.354 | 1.007 | 2.535 | 2.289 |
| 24 | Neptune | true | 12.612 | 3.236 | 3.496 | 2.520 | 1.785 | 3.084 | 2.565 |
| 24 | Ten | false | 41.747 | 32.187 | 25.139 | 22.181 | 22.284 | 17.797 | 16.482 |
| 24 | Ten | true | 66.445 | 40.803 | 30.388 | 27.305 | 26.966 | 20.858 | 19.242 |
| 24 | Catalog | false | 54.168 | 43.399 | 34.565 | 31.018 | 29.539 | 23.742 | 23.468 |
| 24 | Catalog | true | 87.661 | 59.637 | 46.685 | 43.440 | 38.599 | 32.756 | 30.445 |

### Paired change against the previous rewrite

Each cell shows the median final/previous ratio and the number of faster rounds out of 14. A ratio below 1 means a faster final query. Both modes use the full public position result.

| Node | Query | JS off | JS on | Native off | Native on |
| --- | --- | ---: | ---: | ---: | ---: |
| 20 | Neptune | 0.714 (14/14) | 0.731 (13/14) | 0.901 (14/14) | 0.844 (13/14) |
| 20 | Ten | 0.872 (14/14) | 0.878 (14/14) | 0.946 (13/14) | 0.896 (14/14) |
| 20 | Catalog | 0.912 (14/14) | 0.889 (13/14) | 0.965 (12/14) | 0.930 (13/14) |
| 24 | Neptune | 0.753 (14/14) | 0.713 (14/14) | 0.918 (14/14) | 0.842 (14/14) |
| 24 | Ten | 0.880 (14/14) | 0.908 (13/14) | 0.941 (13/14) | 0.920 (14/14) |
| 24 | Catalog | 0.906 (14/14) | 0.931 (13/14) | 0.967 (10/14) | 0.927 (13/14) |

## Cold import and first call

The full catalog queries all 21 bodies at J2000 TT, including nodes, lunar points, and minor bodies. Standalone Neptune is a diagnostic using the same public ephemeris entry. Every observation uses a fresh process. Main and both rewrite packages interleave across timing slots. The operating system file cache may be warm. The JS worker times the ESM import and the first call inside the process. Native workers time the first call after runtime startup. Whole-process medians include process launch, IPC, serializing the checksum, and exit. Native has no directly comparable JS import measurement. Each column gives its own median in milliseconds.

The first table uses the shipped module graph as Node loads it. The second uses equivalent browser-neutral minified consumer bundles running on the same Node executables. The latter compares bundling and parsing; it does not measure network transfer or a browser engine. Each package lane is sampled 20 times and each neutral bundle lane 18 times per query and speed mode.

### Published ESM

| Node | Query | Build | Import (off / on) | First call (off / on) | Import + first (off / on) | Whole process (off / on) |
| --- | --- | --- | ---: | ---: | ---: | ---: |
| 20 | Catalog | main JS | 5.843 / 5.794 | 1.446 / 1.719 | 7.257 / 7.499 | 27.507 / 27.569 |
| 20 | Catalog | previous JS | 4.082 / 4.094 | 5.308 / 5.564 | 9.370 / 9.669 | 29.379 / 29.840 |
| 20 | Catalog | final JS | 2.802 / 2.816 | 5.580 / 5.681 | 8.331 / 8.517 | 28.620 / 28.648 |
| 20 | Catalog | previous native | — | 0.465 / 0.472 | — | 2.873 / 2.834 |
| 20 | Catalog | final native | — | 0.454 / 0.456 | — | 2.932 / 2.927 |
| 20 | Neptune | main JS | 5.815 / 6.192 | 0.240 / 0.350 | 6.054 / 6.556 | 26.315 / 28.343 |
| 20 | Neptune | previous JS | 4.107 / 4.452 | 1.830 / 1.983 | 5.959 / 6.448 | 26.163 / 28.026 |
| 20 | Neptune | final JS | 2.768 / 2.984 | 1.963 / 2.156 | 4.709 / 5.112 | 25.034 / 26.305 |
| 20 | Neptune | previous native | — | 0.093 / 0.100 | — | 2.425 / 2.592 |
| 20 | Neptune | final native | — | 0.091 / 0.097 | — | 2.485 / 2.588 |
| 24 | Catalog | main JS | 6.872 / 6.649 | 1.458 / 1.746 | 8.480 / 8.505 | 40.888 / 39.059 |
| 24 | Catalog | previous JS | 4.109 / 3.789 | 5.894 / 5.825 | 10.421 / 10.072 | 40.920 / 40.828 |
| 24 | Catalog | final JS | 2.977 / 2.884 | 5.994 / 5.815 | 8.937 / 8.736 | 39.202 / 40.702 |
| 24 | Catalog | previous native | — | 0.553 / 0.584 | — | 3.631 / 3.670 |
| 24 | Catalog | final native | — | 0.551 / 0.556 | — | 3.763 / 3.586 |
| 24 | Neptune | main JS | 5.769 / 5.471 | 0.288 / 0.337 | 6.044 / 5.802 | 34.658 / 33.735 |
| 24 | Neptune | previous JS | 3.612 / 3.482 | 1.921 / 1.927 | 5.503 / 5.427 | 34.412 / 33.351 |
| 24 | Neptune | final JS | 2.626 / 2.550 | 1.919 / 1.897 | 4.528 / 4.407 | 33.991 / 32.937 |
| 24 | Neptune | previous native | — | 0.103 / 0.102 | — | 2.898 / 2.630 |
| 24 | Neptune | final native | — | 0.101 / 0.101 | — | 2.910 / 2.694 |

### Neutral consumer bundles

| Node | Query | Build | Import (off / on) | First call (off / on) | Import + first (off / on) | Whole process (off / on) |
| --- | --- | --- | ---: | ---: | ---: | ---: |
| 20 | Catalog | main JS | 1.052 / 1.038 | 1.428 / 1.770 | 2.472 / 2.808 | 22.448 / 23.524 |
| 20 | Catalog | previous JS | 1.366 / 1.379 | 5.334 / 5.503 | 6.704 / 6.861 | 26.682 / 26.964 |
| 20 | Catalog | final JS | 1.402 / 1.395 | 5.251 / 5.525 | 6.645 / 6.927 | 26.466 / 26.889 |
| 20 | Neptune | main JS | 0.537 / 0.538 | 0.206 / 0.315 | 0.748 / 0.859 | 20.716 / 20.069 |
| 20 | Neptune | previous JS | 1.298 / 1.291 | 1.799 / 1.846 | 3.098 / 3.140 | 23.198 / 22.965 |
| 20 | Neptune | final JS | 1.324 / 1.304 | 1.807 / 1.830 | 3.124 / 3.139 | 22.940 / 22.717 |
| 24 | Catalog | main JS | 0.833 / 0.818 | 1.086 / 1.565 | 1.913 / 2.380 | 27.867 / 28.259 |
| 24 | Catalog | previous JS | 1.209 / 1.163 | 4.379 / 4.557 | 5.588 / 5.736 | 31.605 / 30.782 |
| 24 | Catalog | final JS | 1.213 / 1.184 | 4.549 / 4.652 | 5.819 / 5.831 | 31.945 / 31.370 |
| 24 | Neptune | main JS | 0.343 / 0.343 | 0.202 / 0.265 | 0.546 / 0.613 | 25.930 / 25.471 |
| 24 | Neptune | previous JS | 1.126 / 1.086 | 1.352 / 1.588 | 2.488 / 2.701 | 28.507 / 27.960 |
| 24 | Neptune | final JS | 1.129 / 1.098 | 1.627 / 1.622 | 2.749 / 2.723 | 28.509 / 27.848 |

### Module graph and size

The installed graph counts source bytes returned by Node’s loader for the ephemeris import in a separate diagnostic process. The timing workers run without loader instrumentation. The neutral bundle rows report minified and gzip-9 bytes with fflate. Catalog bundles expose the enumeration and full catalog call. The Neptune consumer uses the existing named function from the same package entry.

| Build | Installed modules | Source bytes | Catalog min | Catalog gzip | Neptune min | Neptune gzip |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| main | 25 | 118003 | 51944 | 21093 | 8535 | 4096 |
| previous | 9 | 226481 | 130479 | 93010 | 129319 | 92449 |
| final | 4 | 229225 | 130346 | 92914 | 129185 | 92364 |

Exporting the entire Ephemeris namespace in the same neutral esbuild consumer costs 61,935 minified / 24,623 gzip bytes on main, 138,305 / 96,378 on the previous rewrite, and 138,100 / 96,291 on this rewrite. The full namespace includes exports that the catalog-only consumer can omit. Gzip uses fflate level 9 on all three builds.

### First-call cost by body group

Each group uses one public batch in a fresh Node 24 process. All four groups run per process, in both forward and reverse rotated orders, so each occupies every slot equally often in 16 observations. This measures each group’s cost in the presence of the preceding groups’ initialized state. These medians are not additive. The table shows milliseconds with speeds off / on.

| Body group | Main | Previous | Final |
| --- | ---: | ---: | ---: |
| Sun, Mercury, Jupiter, Uranus and Pluto | 0.201 / 0.255 | 0.755 / 0.758 | 0.775 / 0.806 |
| Moon and the six lunar points | 0.327 / 0.335 | 0.665 / 0.706 | 0.783 / 0.765 |
| Venus, Mars, Saturn and Neptune | 0.125 / 0.148 | 1.914 / 1.882 | 2.240 / 2.256 |
| Chiron, Ceres, Pallas, Juno and Vesta | 0.336 / 0.384 | 0.738 / 0.760 | 0.768 / 0.743 |

## Native development and release profiles

The historical native workers used Dune’s development profile, so all native lanes alongside the historical builds above use that same profile. Dune’s release profile enables additional cross-module optimization. The following comparison compiles the identical final source, with the same compiler, using each profile. Medians use 16 balanced rounds per speed setting. Each warm batch contains complete passes over the 512-date corpus, calibrated separately to at least 20 ms. Each first-call timing uses a new native process at J2000 TT; the process figure covers launch through exit. All paired checksums agree.

| Query | Speeds | Dev warm µs | Release warm µs | Dev first ms | Release first ms | Dev process ms | Release process ms |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Neptune | false | 1.950 | 1.347 | 0.096 | 0.092 | 3.070 | 3.100 |
| Neptune | true | 2.213 | 1.501 | 0.093 | 0.091 | 2.871 | 2.944 |
| Ten | false | 17.203 | 13.616 | 0.476 | 0.477 | 4.070 | 4.246 |
| Ten | true | 19.183 | 15.246 | 0.441 | 0.430 | 3.605 | 3.390 |
| Catalog | false | 20.047 | 16.344 | 0.481 | 0.491 | 3.542 | 3.509 |
| Catalog | true | 25.635 | 21.676 | 0.473 | 0.471 | 3.331 | 3.475 |

The historical standalone Neptune kernel could also be rebuilt from archived source in the release profile. Its position and speed checksums match the validated historical native worker over all 512 epochs. A separate interleaved five-lane run compares both release builds.

| Standalone Neptune | Historical release µs | Final release µs |
| --- | ---: | ---: |
| Speeds false | 0.841 | 1.350 |
| Speeds true | 1.505 | 1.506 |

## Native allocation

Steady-state allocated bytes per query, measured from cumulative GC counters in separate runs after identical warmups. The count includes short-lived objects. The same 512-date corpus is used for timing and allocation measurements.

| Query | Speeds | Previous | Final | Difference |
| --- | --- | ---: | ---: | ---: |
| Neptune | false | 9,088 | 8,992 | -96 |
| Neptune | true | 11,168 | 9,632 | -1,536 |
| Ten | false | 59,003 | 58,307 | -696 |
| Ten | true | 72,646 | 66,070 | -6,576 |
| Catalog | false | 72,879 | 70,983 | -1,896 |
| Catalog | true | 100,262 | 91,286 | -8,976 |

## Catalog coverage

Main and the rewrite both return the same 21 names, in the same order, in both speed modes across the 512-date benchmark corpus. On main, the six lunar points still report their intrinsic angular speed when the caller sets `includeSpeed: false`. The rewrite consistently reports zero speed and a false retrograde flag when speeds are disabled. On the 10,752 speed-enabled body results, the earlier rewrite disagrees with main’s retrograde flag on 14 Chiron, two Ceres and two Pallas samples. These are existing differences between the orbital models. Every timing lane checks results against the matching implementation.

## Apparent position and speed

The corrected Neptune centre and lossless series encodings have separate accuracy checks. For the analytic observation derivative, comparison with the same scientific model using the former centered algorithm covered 8,192 epochs, four barycentric bodies, and mean and true frames. The 65,536 positions, latitudes, ranges and retrograde flags were unchanged. Maximum rate shifts were 3.78e−10 deg/day on Venus, 1.17e−10 on Mars, 7.80e−11 on Saturn and 7.95e−11 on Neptune. Independently extrapolating two symmetric differences of the public trajectory at binary-exact steps checks the entire apparent rate, including retarded emission, observer aberration, precession and optional nutation. On the 1,024-epoch reference subset the largest absolute differences were 2.70e−8, 3.93e−9, 4.24e−11 and 1.79e−8 deg/day respectively. The public regression repeats the independent test at 512 epochs per body and frame. [Catalog tests](js/catalog.test.mjs)

### Historical centered-speed parity

The standalone Fourier before/after audit allows a change of **0.42 microarcseconds/day** in longitude speed. Compared with the same scientific model using the former centered observation, the analytic derivative exceeds that historical parity limit for Venus and Mars. The retained limit is unchanged. With the analytic observation method on both sides, the same audit passes against two saved intermediate builds: one before fallback Earth-row sharing and one using the subsequently discarded Bessel predictor. Both comparisons give exact zero changes in all four fields over all 4,112 samples of each body, including both sides of the fit boundary. [Historical audit](js/audit-barycentric-change.mjs)

The table locates the largest speed change for each affected body. Error is signed relative to a sixth-order numerical derivative of the independently sampled public longitude with binary-exact steps. The table uses h = 1/16 day; the direction of each comparison stayed the same at 1/32, 1/64 and 1/128 day. All three worst cases use nutation. All returned angular coordinates, ranges and retrograde flags agreed at every comparison epoch.

| Body | Worst epoch (JD TT) | Absolute speed shift (µas/day) | Centered error (µas/day) | Analytic error (µas/day) |
| --- | ---: | ---: | ---: | ---: |
| Venus | 2417570.3295898438 | 1.336 | -14.649 | -13.313 |
| Mars | 2342843.8891601562 | 0.445 | +2.157 | +2.602 |
| Saturn | 2524398.8208007812 | 0.286 | +0.322 | +0.036 |


The Venus and Saturn changes are closer to the independently differentiated public trajectory at their worst-shift epochs. Mars moves 0.445 µas/day farther from that reference at its worst-shift epoch. The dense four-body sweep still shows a slightly smaller maximum public-trajectory derivative error for each body individually. These are trajectory-consistency measurements. Absolute accuracy against Horizons has its own fixture tests. [Rate diagnostic](js/audit-observation-rate.mjs)

## Reproduce the comparison

Build and save each complete JS package and native worker before changing the kernel. The historical ten-body worker is the original pre-Neptune binary. For the historical standalone lane, the updated harness is linked against the archived OCaml library containing the old Neptune series. We checked all five returned fields against the historical JS build on every one of the 512 dates, with and without speeds. All retrograde flags agreed. The maximum discrepancies were 1.6e−13° in position, 8.6e−14 AU in distance and 1.0e−10°/day in speed.

```sh
npm --prefix ocaml/js run build
dune build ocaml/bench/ephemeris_bench.exe
dune build --profile release --build-dir "$PWD/.cache/bench-ephemeris-release" ocaml/bench/ephemeris_bench.exe
node ocaml/js/audit-observation-rate.mjs CENTERED_SCIENTIFIC_DIST/ephemeris.js
node ocaml/js/audit-observation-rate.mjs CENTERED_SCIENTIFIC_DIST/ephemeris.js --dense
node ocaml/js/bench-ephemeris.mjs --bodies Neptune --paired \
  --current-js FINAL_DIST/ephemeris.js --current-native FINAL_WORKER \
  --previous-js PREVIOUS_DIST/ephemeris.js --previous-native PREVIOUS_WORKER \
  --historical-js HISTORICAL_DIST/ephemeris.js --historical-native HISTORICAL_NEPTUNE_WORKER
node ocaml/js/bench-barycentric-startup.mjs PREVIOUS_DIST/ephemeris.js \
  --current-js FINAL_DIST/ephemeris.js --with-main --both-speeds --cold-bodies Catalog,Neptune \
  --native-workers PREVIOUS_WORKER FINAL_WORKER
python3 ocaml/bench/bench_native_profiles.py dev=FINAL_DEV_WORKER release=FINAL_RELEASE_WORKER
```

Repeat the warm command for `--bodies Ten` and `--bodies Catalog` with the archived ten-body/catalog worker. Run both commands with each Node executable. Add `--groups` to the cold command for the group attribution or `--neutral` to benchmark the neutral consumer bundles and print source-graph and compressed sizes. The `paired` lines show the median within-round final/comparator ratio and the number of rounds the final lane completed faster.
