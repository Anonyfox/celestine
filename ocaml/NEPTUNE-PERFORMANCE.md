# Neptune accuracy update and ephemeris performance

For the subsequent Earth observer changes, see the [updated performance measurements](EARTH-PERFORMANCE.md).

The build measured here includes the Neptune position correction, the packed planet and calendar data, and the lunar and harmonic changes below. The previous rewrite was saved immediately before this work. Main JS is built from Git object `c71bcc7e9572`. Measurements are local to an Apple M5 on arm64 macOS with OCaml 5.4.1.

## Warm queries

Each result is a median in microseconds per query. Ten bodies means Sun through Pluto. The 21-body catalog includes nodes, lunar points and minor bodies. Each lane consumes longitude, latitude, distance, speed and the retrograde flag for every returned body. The 512 evenly spaced TT epochs span 1800–2200. Each batch traverses the whole grid at least once and is independently calibrated to at least 20 ms. Ten balanced rounds rotate the five lanes and the workloads. Native timings are inside persistent workers, excluding IPC. The harness verifies a numerical checksum for every timed batch.

| Node | Query | Speeds | Main JS | Previous JS | Final JS | Previous native | Final native |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: |
| 20 | Moon | false | 6.104 | 8.172 | 5.297 | 5.929 | 5.066 |
| 20 | Moon | true | 8.127 | 11.988 | 5.964 | 7.470 | 5.573 |
| 20 | Ten | false | 53.987 | 43.353 | 34.887 | 27.643 | 26.122 |
| 20 | Ten | true | 85.097 | 56.411 | 41.360 | 32.954 | 28.941 |
| 20 | Catalog | false | 58.810 | 47.840 | 43.912 | 31.189 | 29.718 |
| 20 | Catalog | true | 97.173 | 66.379 | 59.873 | 41.286 | 38.090 |
| 24 | Moon | false | 5.408 | 6.529 | 4.406 | 5.301 | 4.280 |
| 24 | Moon | true | 6.839 | 8.745 | 4.840 | 6.373 | 4.701 |
| 24 | Ten | false | 44.020 | 31.617 | 27.592 | 23.288 | 21.021 |
| 24 | Ten | true | 75.181 | 41.624 | 34.704 | 28.028 | 25.682 |
| 24 | Catalog | false | 51.932 | 38.972 | 34.247 | 27.291 | 25.535 |
| 24 | Catalog | true | 88.896 | 54.830 | 47.172 | 36.176 | 33.350 |

## Comparison with the rewrite before the Pluto update

The saved build predates the preceding Pluto coefficient and lunar event changes. It is the same historical comparator identified as the previous rewrite in [the progressed-event measurements](PROGRESSED-EVENT-MEASUREMENTS.md#ten-body-ephemeris-check). These independent runs compare that build directly with the final Neptune build on the same host. Values are microseconds per ten-body query with speeds.

| Node | Main JS | Pre-Pluto JS | Final JS | Pre-Pluto native | Final native |
| --- | ---: | ---: | ---: | ---: | ---: |
| 20 | 86.106 | 52.207 | 44.835 | 34.503 | 29.423 |
| 24 | 69.777 | 43.238 | 34.112 | 27.775 | 25.212 |

## Cold catalog

Each JS sample starts a fresh process, imports the package and calls the entire 21-body catalog without speeds at J2000 TT. Process startup is excluded. Eighteen rotating rounds include main, previous and final. Each value is an independent median in milliseconds. The median of the total can differ from the sum of the component medians.

| Node | Build | Import | First catalog | Combined |
| --- | --- | ---: | ---: | ---: |
| 20 | main | 6.129 | 1.557 | 7.736 |
| 20 | before | 5.137 | 6.296 | 11.327 |
| 20 | after | 4.925 | 5.823 | 11.004 |
| 24 | main | 4.832 | 1.186 | 6.019 |
| 24 | before | 4.296 | 4.871 | 9.149 |
| 24 | after | 3.777 | 4.658 | 8.459 |

The rewrite's combined cold time improved on both Node versions. Main's combined cold medians were still lower, at 7.736 versus 11.004 ms on Node 20 and 6.019 versus 8.459 ms on Node 24. The steady-state rows above exclude first-use work.

## Bundles

Neutral-platform ESM consumer, esbuild minification and fflate gzip level 9, in bytes. These measurements include the entire integrated change.

| Ephemeris import | Previous minified | Final minified | Previous gzip | Final gzip |
| --- | ---: | ---: | ---: | ---: |
| Sun position | 5,972 | 5,958 | 3,010 | 2,997 |
| Mercury position | 8,992 | 8,978 | 4,480 | 4,474 |
| Epoch API (`atTT`) | 141,131 | 130,561 | 98,348 | 92,988 |
| Full namespace | 150,271 | 139,035 | 102,051 | 96,628 |

## Where the time and memory went

A Node 24 CPU profile of 80,000 ten-body speed queries originally put 5,444 samples in the VSOP harmonic evaluator, 4,864 in barycentric state evaluation, and 3,734 in lunar evaluation and its sine/cosine helper. A separate 200,000-query Moon speed profile attributed 5,192 samples to sine/cosine and 633 to garbage collection before this work. Afterward the corresponding counts were 1,920 and 148. These sampling counts identify where CPU time was spent. Use the interleaved timing table for speed comparisons.

- **Lunar series.** Of 139 supplementary distance harmonics, 83 use a cosine already needed by a longitude harmonic. Cosine is even, so all four angular multipliers can change sign without changing the value. The generator combines those integer amplitudes. A further 71 planetary perturbations share their frequency between longitude and range. The fixed phase difference rotates the range coefficients once at first use so every query reuses the longitude sine and cosine.
- **Harmonic evaluation.** The angular reduction is unchanged. Degree-eight polynomials in the squared residual use two short Horner chains. The cosine preserves its exact constant and slope at the origin. [The coefficient generator](gen/harmonic_polynomials.py) uses 90-digit decimal arithmetic. The independent platform-trigonometry test covers 170,089 angles with the existing 6e−16 threshold. The largest errors were 3.33e−16 on native and 3.97e−16 on Node.
- **Allocation.** Native OCaml with the standard compiler was boxing two floats in a fresh tuple for each term. One two-float record local to the numerical call now carries these values through the series loops. Calls share no mutable result state. The following figures are steady-state bytes allocated per query, obtained from the *same archived binaries* used for timing. The OCaml runtime reports allocation at process exit. Subtracting otherwise identical runs removes worker startup and first-use table decoding.

| Query | Speeds | Previous bytes | Final bytes |
| --- | --- | ---: | ---: |
| Moon | false | 36,096 | 17,552 |
| Moon | true | 49,192 | 15,216 |
| Ten | false | 165,875 | 60,563 |
| Ten | true | 205,014 | 72,726 |
| Catalog | false | 177,471 | 72,639 |
| Catalog | true | 228,910 | 97,582 |

The kernel-only numerical comparison keeps the preceding planet models on both sides to isolate the lunar and harmonic changes. It covers 81,960 body results (2,049 epochs from 1600–2400, ten bodies, both speed and nutation settings). The maximum difference anywhere was below 7.4e−9 arcseconds in longitude and 7.5e−6 arcseconds/day in speed. The Moon longitude was identical in every case and the maximum range change was under 0.1 micrometre. This measures implementation agreement. The separate Neptune reference tests measure accuracy against independent physical data.

## Transfer size and isolated calls

| Neutral ESM import | Previous minified / gzip bytes | Final minified / gzip bytes |
|---|---:|---:|
| Full Ephemeris | 150,271 / 102,051 | 139,035 / 96,628 |
| Ephemeris `atTT` | 141,131 / 98,348 | 130,561 / 92,988 |
| Full Events | 184,813 / 115,481 | 170,129 / 109,720 |

The small-body polynomial coefficients retain their original integer values. Individual
blocks decode on demand. A full query amortizes the barycentric Earth state across several
planets. An isolated Neptune query has to calculate that state itself. A separate Node 24
CPU profile of 500,000 isolated calls attributed 82.5% of inclusive time to that Earth
calculation. This workload does not share the speedups in the ten-body table.

In a separate paired warm JS measurement, standalone Neptune with speeds went
from 3.22 to 4.54 µs on Node 20 and from 3.00 to 4.21 µs on Node 24.
Position-only went from 1.98 to 4.15 µs and from 1.83 to 3.67 µs respectively.

## Reproduce

Save the complete previous rewrite package and native worker before building the new version. Run the five-lane timings and cold comparison with each Node executable.

```sh
dune build ocaml/bench/ephemeris_bench.exe
npm --prefix ocaml/js run build
node ocaml/js/bench-ephemeris.mjs --bodies Moon,Ten,Catalog \
  --previous-js PREVIOUS_DIST/ephemeris.js --previous-native PREVIOUS_WORKER
node ocaml/js/bench-barycentric-startup.mjs PREVIOUS_DIST/ephemeris.js --with-main
python3 ocaml/bench/allocated_words.py PREVIOUS_WORKER _build/default/ocaml/bench/ephemeris_bench.exe
node --cpu-prof --cpu-prof-interval=120 ocaml/js/profile-ephemeris.mjs Moon
node --cpu-prof --cpu-prof-interval=120 ocaml/js/profile-ephemeris.mjs Ten
```

The same profiling script accepts an archived ephemeris JS path as its second argument. Repeating the five-lane run with `--bodies Ten` and the saved pre-Pluto artifacts produces the historical comparison.
