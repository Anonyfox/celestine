# Barycentric evaluator on both runtimes

The starting point for this comparison is the rewrite with the
[Venus, Mars and Saturn correction](BARYCENTRIC.md) already applied. Main
is the original JavaScript implementation at `c71bcc7e9572`. Both release
targets run the same OCaml numerical kernel. No C stub or generated-JS patch
is involved.

## Where the time went

In a Node 24 CPU profile of 60,000 ten-body position-only calls, the
barycentric state loop accounted for 1,182 of 2,711 leaf samples (44%).
The old loop evaluated each retained harmonic separately, even for
many weak terms with nearby frequencies. The lunar series also showed up in
the callback adapters for its array traversals. The Moon now uses indexed
loops with the same summation order.

For Earth, Venus, Mars and Saturn, the generator groups small, closely
spaced Fourier terms. Subtracting a common carrier frequency leaves a
slowly varying amplitude. The generator represents that amplitude with
Chebyshev polynomials on a fixed TT interval. At runtime the evaluator
differentiates the polynomials, rotates the components back by the carrier
angle, and applies the product rule to obtain velocity and acceleration.
Large and isolated terms remain in the Fourier sum. Exactly zero vertical
components require no arithmetic. The phase kernel rotates from the nearest
of 1,024 tabulated directions and uses platform trig beyond its tested range.

The fast interval extends 0.201 Julian millennia on each side of J2000,
covering the 1800–2200 benchmark. Outside it the evaluator sums the full
retained Fourier spectrum. The tables store frequencies and coefficient
residuals as exact integers and defer decoding the fallback rows until
needed. Both packed formats use direct decoder calls in generated JavaScript. The model still uses target motion for light time and observer
velocity for aberration even when the caller requests position alone.
There is no cache of answers by date.

## Accuracy evidence

A fresh Horizons run reproduced both the 301-row, 15-body catalog and the lunar
orbital-element fixture byte for byte. The maxima below are the worse of
native OCaml and generated JS across the catalog epochs. The longitude maxima
agree with the previous corrected rewrite to the six decimal places shown.

| Body | Longitude, arcsec | Latitude, arcsec | Distance, km | Longitude speed, arcsec/day |
| --- | ---: | ---: | ---: | ---: |
| Venus | 0.136473 | 0.066888 | 22.853 | 0.013283 |
| Mars | 0.361333 | 0.048753 | 76.715 | 0.002959 |
| Saturn | 0.474815 | 0.088536 | 602.920 | 0.018423 |

<details>
<summary>Full held-out catalog, with the same units</summary>

| Body | Longitude, arcsec | Latitude, arcsec | Distance, km | Longitude speed, arcsec/day |
| --- | ---: | ---: | ---: | ---: |
| Sun | 0.240463 | 0.113801 | 120.783 | 0.015878 |
| Moon | 1.310247 | 0.283873 | 0.234 | 0.269603 |
| Mercury | 0.510292 | 0.324048 | 346.057 | 0.089956 |
| Venus | 0.136473 | 0.066888 | 22.853 | 0.013283 |
| Mars | 0.361333 | 0.048753 | 76.715 | 0.002959 |
| Jupiter | 1.366371 | 0.549771 | 3406.774 | 0.059138 |
| Saturn | 0.474815 | 0.088536 | 602.920 | 0.018423 |
| Uranus | 3.251663 | 0.424721 | 14656.663 | 0.002811 |
| Neptune | 4.520993 | 0.282049 | 20245.379 | 0.005774 |
| Pluto before JD 2488069 TT | 3.163328 | 0.352357 | 46102.869 | 0.070040 |
| Pluto from JD 2488069 TT | 2.456265 | 0.112357 | 34608.367 | 0.074365 |
| Chiron | 0.525923 | 0.268319 | 13095.063 | 0.019832 |
| Ceres | 0.439325 | 0.411735 | 1219.552 | 0.020081 |
| Pallas | 0.315257 | 0.469517 | 645.585 | 0.023239 |
| Juno | 0.437135 | 0.419238 | 535.925 | 0.016888 |
| Vesta | 0.383710 | 0.322810 | 1113.861 | 0.009321 |

</details>

The native and JS tests compare the interpolated bands against a separate
implementation that differentiates each original Fourier term using platform
trig. Across 5,216 samples including both sides of the joins, the largest
single-band component differences were 1.239 × 10⁻¹³ AU (1.85 cm),
8.188 × 10⁻¹⁵ AU/day and 3.727 × 10⁻¹⁶ AU/day². The phase test covers
170,089 angles with a maximum absolute error of 3.331 × 10⁻¹⁶.

A separate public-API sweep compares 4,112 TT epochs from 1500 to 2500
against the previous generated JS. Across the three planets the largest
changes were 0.000000102″ in longitude, 0.000000102″ in latitude, 3.5 cm
in range and 0.000000410″/day in speed. Positions with and without speed
agreed exactly there. The Moon was unchanged in all four fields. These
are empirical maxima. The direct Fourier fallback avoids extrapolating
the polynomials but does not extend the physical model’s accuracy guarantee.

## Timings and size

Darwin arm64. Times are median wall microseconds per call over 512 TT
epochs across 1800–2200. Each workload is calibrated before the ten
measured rounds. Each round visits every body and both speed modes.
The five implementations rotate slots in both directions. Native runs
in persistent worker processes with IPC outside the clocks. The machine
was shared with other active processes, so the two native runs are shown
separately. The final column is the median of paired rewrite/main time
ratios. It need not equal the ratio of the two overall medians.

| Node | Workload | Speed | Main JS | Previous JS | Current JS | Previous native | Current native | Paired JS/main |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 20 | Venus | no | 14.980 | 20.394 | 17.180 | 16.446 | 12.675 | 1.151 |
| 20 | Venus | yes | 28.232 | 24.006 | 18.937 | 19.865 | 13.126 | 0.621 |
| 20 | Mars | no | 23.341 | 33.738 | 29.102 | 26.254 | 21.689 | 1.153 |
| 20 | Mars | yes | 42.693 | 35.821 | 28.677 | 29.197 | 22.228 | 0.666 |
| 20 | Saturn | no | 21.760 | 40.419 | 18.290 | 27.867 | 13.128 | 0.778 |
| 20 | Saturn | yes | 38.033 | 41.416 | 18.239 | 30.238 | 13.708 | 0.466 |
| 20 | Ten | no | 96.769 | 164.861 | 91.002 | 91.778 | 63.257 | 0.859 |
| 20 | Ten | yes | 166.850 | 169.202 | 114.599 | 89.660 | 66.773 | 0.684 |
| 20 | Catalog | no | 120.721 | 162.272 | 110.820 | 93.442 | 67.876 | 0.915 |
| 20 | Catalog | yes | 196.182 | 193.572 | 146.065 | 119.514 | 84.435 | 0.728 |
| 24 | Venus | no | 13.571 | 20.149 | 15.192 | 16.091 | 11.293 | 1.139 |
| 24 | Venus | yes | 27.310 | 18.114 | 15.603 | 17.290 | 12.084 | 0.569 |
| 24 | Mars | no | 21.499 | 32.711 | 23.599 | 25.107 | 19.604 | 1.051 |
| 24 | Mars | yes | 39.167 | 30.793 | 24.483 | 24.878 | 19.495 | 0.647 |
| 24 | Saturn | no | 19.508 | 30.787 | 14.571 | 27.384 | 12.797 | 0.686 |
| 24 | Saturn | yes | 36.341 | 34.167 | 14.343 | 30.832 | 12.437 | 0.410 |
| 24 | Ten | no | 90.274 | 116.501 | 73.996 | 73.461 | 48.861 | 0.748 |
| 24 | Ten | yes | 152.578 | 162.722 | 89.984 | 95.712 | 62.293 | 0.596 |
| 24 | Catalog | no | 105.698 | 140.462 | 87.487 | 85.984 | 60.862 | 0.748 |
| 24 | Catalog | yes | 180.848 | 184.705 | 113.005 | 102.612 | 73.744 | 0.624 |

Ten includes the ten major bodies. Catalog includes all 15 physical bodies
and six derived lunar points. An earlier workload-blocked run also found a
ten-body and catalog win on both Node versions. Individual Venus and Mars
position-only results varied across runs. In the final paired comparison,
Venus took 15.1% and 13.9% longer than main on Node 20 and 24. Mars took
15.3% and 5.1% longer. All three individual planets beat main with speeds.

### Fresh-process cost

Each entry is a median in milliseconds from 16 fresh processes per build.
Before and after alternate order. The first call collects the whole catalog
at J2000 without speeds. The combined column excludes Node process startup.

| Node | Rewrite | Import | First call | Import + first call |
| --- | --- | ---: | ---: | ---: |
| 20 | before | 15.955 | 12.392 | 28.370 |
| 20 | after | 15.929 | 20.243 | 36.965 |
| 24 | before | 14.644 | 9.640 | 25.047 |
| 24 | after | 13.521 | 15.211 | 28.089 |

### Published consumer sizes

Measured with esbuild on neutral-platform ESM and fflate gzip level 9.

| Consumer | Previous minified | Current minified | Previous gzip | Current gzip |
| --- | ---: | ---: | ---: | ---: |
| Shared epoch (`atTT`) | 195,642 | 149,215 | 100,908 | 99,538 |
| Complete ephemeris | 204,904 | 158,574 | 104,876 | 103,261 |
| Natal chart | 225,492 | 178,473 | 115,024 | 111,930 |

A native regression test starts four OCaml domains together against cold
tables and checks both contemporary and fallback dates. Numeric evaluation
takes place outside the table lock. The wall timings above measure one
caller and do not establish parallel throughput. Small shared-binding changes keep
the existing Houses, Zodiac and Aspects consumer size ceilings intact.

The final profile attributed 1,087 of 3,225 leaf samples to the state loop (34%). Profile sample shares locate work. The paired wall timings above quantify the speed change.

## Reproducing the measurements

Save the entire previous JS distribution and its native worker before
rebuilding. Both workers need the same workload selectors. Run these commands
from the repository root with each Node version.

```sh
npm --prefix ocaml/js run build
node ocaml/js/bench-ephemeris.mjs --barycentric \
  --previous-js /path/to/previous/dist/ephemeris.js \
  --previous-native /path/to/previous/ephemeris_bench.exe
node ocaml/js/bench-barycentric-startup.mjs /path/to/previous/dist/ephemeris.js
node --cpu-prof ocaml/js/profile-barycentric.mjs
node --cpu-prof ocaml/js/profile-barycentric.mjs /path/to/previous/dist/ephemeris.js
node ocaml/js/audit-barycentric-change.mjs /path/to/previous/dist/ephemeris.js
node ocaml/js/audit-accuracy.mjs
npm --prefix ocaml/js test
```

The [fixture instructions](test/accuracy/README.md) describe the TT/TDB
conversion, Horizons vector settings and frame cross-check.
