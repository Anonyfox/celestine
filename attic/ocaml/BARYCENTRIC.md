# Venus, Mars and Saturn against Horizons

## Why the Earth radius experiment changed sign

At JD 2446782.7127802996 TT (18 December 1986), the legacy heliocentric
Earth radius was 114.712 km too large and Venus's was 101.520 km too small
against geometric DE441 body-centre vectors. Apparent geocentric direction
depends on the *difference* between the target at emission and Earth at
reception. Only the component of their relative error perpendicular to the
line of sight changes direction to first order. Its angular effect grows as
geocentric distance shrinks. The component along the line of sight changes
range. A correction to Earth's radius thus has a different projection for each
body and date.

At JD 2495026.7541705235, Earth's radius was 39.031 km too small and Mars's
heliocentric longitude was 0.247″ too low. Correcting just Earth's radius
removed part of a cancellation. Maximum Mars longitude error on the independent
grid rose from 0.703″ to 0.730″ and maximum range error from 403 to 413 km,
while maximum Venus longitude error fell from 0.667″ to 0.445″. At the old
worst Mars range epoch (JD 2408207.2398623982), Mars's own heliocentric
radius was already 268.210 km too large. A single observer correction
could not account for that error.

## What changed

Earth and the three targets now use Bretagnon and Francou's VSOP87E Cartesian
series in one J2000 barycentric frame. The generator groups terms by frequency
and polynomial order across the three axes. The evaluator differentiates the
series analytically for velocity and acceleration. These derivatives give
local quadratic states for the two light-time iterations and for the
±0.001-day speed samples. Stellar aberration uses the observer's barycentric
velocity. The final rotation returns the same mean or true equinox of date
as the public API previously returned. The barycentric Earth state is
calculated once per shared epoch when a caller requests one of these bodies.
Other models keep their own heliocentric or lunar observer conventions.
Runtime dependencies and public APIs are unchanged.

Saturn entered this change because the old Mars and Saturn longitude errors
cancelled near a relative crossing at JD 2453693.353616947 TT. Its time error
was +65.3 s before, +83.9 s with only Mars corrected, and +4.8 s after
correcting Saturn. The 75 s limit is unchanged.

## Independent measurements

The [complete 301-row catalog audit](ACCURACY.md) includes all 15 physical
bodies on native OCaml and generated JavaScript. The other twelve bodies'
results did not change. On the separate established Horizons fixtures the
following are maximum absolute errors across the full date sets.

| Body and number of epochs | Longitude before → after (″) | Latitude before → after (″) | Range before → after (km) |
| --- | ---: | ---: | ---: |
| Venus, 148 | 0.579 → 0.140 | 0.439 → 0.100 | 186.9 → 29.0 |
| Mars, 148 | 1.173 → 0.418 | 0.682 → 0.081 | 488.3 → 184.4 |
| Saturn, 123 | 1.658 → 0.491 | 1.033 → 0.079 | 10,376.1 → 681.3 |

At the original Venus epoch signed apparent longitude error fell from
+0.66714″ to +0.01008″ and range error from +124.99 km to +12.40 km. At the
two diagnostic Mars epochs, signed longitude error fell from −0.70342″ to
−0.19620″ and signed range error went from +402.71 km to −45.85 km.

The original short ingress brackets are useful for timing. At the worst
Venus mean-equinox ingress, subtracting two rounded angles only 58.4 s
apart gave an apparent speed discrepancy of 0.455″/day. The wider,
four-sample DE441 derivative at the same epoch gives 0.00078″/day.
Across the same 24 mean and true ingress midpoints, maximum speed error is
0.03372″/day for main and 0.01588″/day for the rewrite. The rewritten speed
must beat the main comparison and meet an absolute 0.016″/day ceiling.
The original event times, station thresholds and crossing tolerances remain
in force.

## Reproduction

- Run `python3 ocaml/gen/barycentric/series.py` to regenerate the four
  coefficient files from the pinned [VSOP87 distribution](https://github.com/ctdk/vsop87/tree/faa11898fc4c683e068fc056a9a68c71534e0d42).
  The selection uses term amplitude over 1800–2200. Saturn uses a larger
  linear cutoff because of its greater distance. Neither cutoff bounds
  aggregate or out-of-interval error.
- Run `node scripts/horizons/fetch-fixtures.mjs --rewrite-barycentric` for
  the diagnostic vectors and ingress rates. See the [fixture conventions](test/accuracy/README.md)
  and [Horizons reference manual](https://ssd.jpl.nasa.gov/horizons/manual.html).
- Run `node --import tsx ocaml/gen/barycentric/diagnose.mjs` to compare
  the original heliocentric models to those vectors.
- Run `npm --prefix ocaml/js test` and `node ocaml/js/audit-accuracy.mjs`
  for both runtime targets, the independent grid and the established fixtures.
  The six lunar points are derived conventions. They are outside the 15-body
  DE441 position table and retain their separate orbital-element and identity checks.

## Historical timing and size before optimizing the evaluator

See [the evaluator measurements](BARYCENTRIC-PERFORMANCE.md) for the current results.

Darwin arm64, microseconds per call, 512 TT epochs across 1800–2200.
The five implementations ran in the same benchmark with ten measured rounds,
rotating order and direction. Counts were calibrated per implementation.
Native numbers are worker wall time excluding IPC. “Before” is the rewrite
immediately before this correction. Main is c71bcc7e9572. Catalog timings
include all 15 physical bodies and six derived lunar points.

| Node | Workload | Speed requested | Main JS | Rewrite JS before | Rewrite JS after | Native before | Native after |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: |
| 20 | Mars | no | 9.721 | 2.499 | 12.034 | 1.222 | 10.580 |
| 20 | Mars | yes | 17.197 | 4.460 | 12.011 | 2.271 | 10.548 |
| 20 | Ten | no | 39.957 | 27.393 | 46.493 | 12.245 | 30.480 |
| 20 | Ten | yes | 66.452 | 38.122 | 54.111 | 19.387 | 36.818 |
| 20 | Catalog | no | 49.667 | 36.037 | 56.441 | 16.895 | 35.949 |
| 20 | Catalog | yes | 82.200 | 55.830 | 72.875 | 28.989 | 47.868 |
| 24 | Mars | no | 10.623 | 2.809 | 13.674 | 1.356 | 11.223 |
| 24 | Mars | yes | 18.585 | 5.086 | 13.749 | 2.554 | 11.952 |
| 24 | Ten | no | 43.767 | 29.542 | 51.532 | 13.722 | 34.287 |
| 24 | Ten | yes | 69.790 | 41.595 | 57.949 | 21.644 | 40.260 |
| 24 | Catalog | no | 51.286 | 36.872 | 58.150 | 18.020 | 38.290 |
| 24 | Catalog | yes | 76.661 | 52.191 | 69.098 | 28.493 | 46.651 |

The new series cost CPU on both runtime targets. With speed requested, the
ten-body and catalog calls still outperform main JS on both Node versions.
Without speed, generated JS is slower than main on both workloads. The kernel
still needs target velocity for light time and observer velocity for aberration.

To repeat with saved builds, copy the previous preview's entire JS dist
directory and native ephemeris benchmark executable before rebuilding. Pass
`--previous-js /path/to/old/dist/ephemeris.js --previous-native /path/to/old/worker`
to `node ocaml/js/bench-ephemeris.mjs`. With only the current build, use
`--speed-comparison` to compare main, the current rewrite and native.

The complete ephemeris consumer grew from 104,053 to 204,904 minified bytes
and from 58,295 to 104,876 gzip bytes. The natal chart grew from 67,526 to
115,024 gzip bytes. The root TypeScript package and its budgets are unchanged.
