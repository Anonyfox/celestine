# Where the rewrite does the calculation

The [ephemeris performance measurements](EPHEMERIS.md#harmonic-series-performance) supersede the ephemeris timings and sizes recorded in this audit.

The [lower-level API measurements](FOUNDATIONS.md) cover the completed Zodiac catalogue and the current full Time, Zodiac, Aspects, Houses and Ephemeris bundle sizes.

The native library and the Melange package use the same OCaml sources. The root
TypeScript package in `src/` is still the reference implementation and a separate
product build. Moving a calculation in the rewrite does not change that package.

| Calculation | Owner in `ocaml/lib/` | Callers and policy |
| --- | --- | --- |
| Separation, phase, orb inclusion, out-of-sign status | `aspect_kernel.ml`, exposed by `Aspects` | Charts match within a moving set. Transits and progressions can match against fixed natal positions. Their orb tables and body filters remain caller policy. The JS adapter derives the default major aspects and configuration from the OCaml rules. |
| Seven aspect patterns | `aspect_patterns.ml`, exposed by `Aspects` | Pattern detection consumes aspect edges. It does not recalculate body positions or match their longitudes again. |
| House geometry, polar fallback and cusp membership | `houses.ml` | Charts, transit placements and transit house changes call `Houses.house_of`. All seven systems use the same membership test, including decreasing cusp rings. |
| Body identities, ordering and default groups | `body_catalog.ml` | The ephemeris dispatcher, JS enumeration and chart major-body selection use the native catalogue. JS validates external names. |
| Positions at a TT instant and model selection | `ephemeris.ml` | A batch shares the Earth observation epoch. Charts, searches and progressions request ephemeris positions. The fitted and fallback minor-body paths share the Kepler conversion in `minor_planet.ml`. |
| VSOP evaluation and apparent geocentric positions | `harmonics.ml` and `observation.ml` | Earth and the planets share one series loop. Full Earth derivatives and the leading-harmonic estimate for planetary light time retain different accuracy contracts. |
| Spherical vectors, observer frames and horizontal coordinates | `frames.ml` | Observation, lunar orbit and eclipse geometry reuse the vector operations. Chart day/night needs the apparent Sun at the observer, with parallax. |
| Circular differences, ordered longitudes and opposite points | `angular_geometry.ml` | Aspects, events, houses, zodiac and lunar nodes share the applicable operations. Named and catalogue south nodes use the same opposite-point calculation. |

## Boundaries that matter

* Cusp membership is ordered. A longitude one float west of zero is still west
  of the cusp even if adding 360 rounds to exactly 360. A published ephemeris
  longitude instead has to be in [0, 360). The public time normalizer retains
  its separately tested rounding contract.
* An exact event search needs a signed residual at each endpoint and a root
  in time. An aspect at an instant needs an unsigned separation, an orb and
  relative motion. Events share circular geometry and ephemeris samples with
  aspects. The private numerical search kernel is in `event_search.ml`.
  `events.ml` uses it for exact angles, connected orb windows, ingresses and
  retrograde timing. See [event search](EVENTS.md) for the public contracts.
* Progressions owns the symbolic clock, the solar arc and the choice of angle
  policy. Every directed placement follows the Sun's speed under solar arc.
  It exposes speed per symbolic TT day and per target UT day. Events uses the
  same clock to date exact hits. See [Progressions](PROGRESSIONS.md).
* The audit included the legacy chart, transit, progression, event, retrograde
  and precise directories as well as their namesake kernels. The old chart
  placement wrappers, transit pair matching, progressed aspects, body dispatch
  and fitted-orbit selection are represented by the owners above. Legacy
  reporting APIs such as retrograde progress
  and progressed-angle policies are separate higher-level work. Their continued
  presence in the reference tree does not imply parity in the rewrite.

## Accuracy and shipped sizes

On the 1,750 fixed-point aspect cases, native and generated JS had zero
separation, deviation or phase mismatches. Main had 500 phase mismatches and a
maximum separation error of 0.340 arcseconds. The Swiss house grid covers 840
cusps. Below the polar circles the maximum errors were 0.000000176″ on main
and 0.001349″ on the rewrite. Inside the circles they were 180° and
0.000000174″ respectively.

Across 260 TT inputs, all 21 bodies and both nutation settings (10,920
positions), maximum change from the previous rewrite was 0.0000000524″ in
longitude, 0.000000000154″ in latitude, 0.0000524″/day in longitude speed
and 3.56e-15 AU in distance. The samples include the edges of the fitted
minor-body interval. This consolidation does not introduce new ephemeris
coefficients or extend the interval of validity. Separately, against the Horizons
fixtures, maximum absolute longitude errors were 0.3053″ for the Sun, 1.1189″
for Mercury and 7.5831″ for the Moon. The largest lunar ingress-speed error
was 2.934″/day on the rewrite and 553.600″/day on main.

The minified/gzip-9 sizes of the complete namespaces are 12,884/4,888 bytes
for Aspects, 7,732/3,394 for Houses and 88,837/50,828 for Ephemeris. The
branch's consumer-size limits were tightened to the measured values.

## Timings on Apple silicon

Median microseconds per call against main `c71bcc7e9572`. Native is wall time
from a separate process. Each Node run includes a fresh native measurement.

| Workload | Main 20 | Rewrite 20 | Native | Main 24 | Rewrite 24 | Native |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 21-body aspects and patterns | 86.097 | 27.855 | 11.721 | 97.437 | 28.580 | 13.914 |
| Seven house systems | 6.637 | 2.242 | 1.178 | 4.780 | 1.472 | 0.860 |
| Place 21 longitudes | 2.933 | 0.178 | 0.238 | 2.517 | 0.147 | 0.218 |
| Mercury with speed | 12.114 | 8.793 | 3.488 | 11.865 | 8.948 | 3.474 |
| Ten positions with speeds | 94.917 | 79.717 | 28.533 | 78.884 | 60.731 | 26.105 |
| Full catalogue with speeds | 96.207 | 87.210 | 36.398 | 86.358 | 70.326 | 34.391 |

The following comparison instead runs the previous and current rewrite on the
same 64 dates, alternating their order. The position checksum consumes all
coordinates, speed and retrograde state. The two benchmark drivers have
different date grids and should only be compared within a table.

| Workload | Previous 20 | Current 20 | Previous 24 | Current 24 |
| --- | ---: | ---: | ---: | ---: |
| Ten with speeds | 60.340 | 59.765 | 74.661 | 64.204 |
| Ten without speed | 38.761 | 36.876 | 33.439 | 33.024 |
| One Mercury with speed | 7.123 | 7.383 | 6.550 | 7.206 |
| Solar-arc aspects | 47.116 | 44.869 | 41.624 | 39.426 |

The isolated Mercury lookup took 3.7% longer on Node 20 and 10.0% longer on
Node 24 than the preceding rewrite, while remaining faster than main on both.
Pallas without speed on Node 20 also warrants watching. Its paired rewrite/main
ratio was 1.017 in this run. Other measured catalogue rows had paired ratios
below one on both runtimes.

## Reproducing the checks

Run `npm --prefix ocaml/js test` and `dune build -p celestine @install @runtest`.
The native ownership test covers the floats on either side of every sign
boundary and checks Houses, Zodiac and Aspects together at zero. The catalogue
test checks exact named/catalogue node agreement. `accuracy-aspects.mjs` and
`compare-houses.mjs` in `ocaml/js/` run the dedicated reference grids.

For each Node executable run `ocaml/js/bench-aspects.mjs`,
`ocaml/js/bench-houses.mjs` and `ocaml/js/bench-ephemeris.mjs --catalog`
with that executable. They build main from its Git object and include native
wall timings. To compare two rewrite builds, save the earlier complete ESM
dist directory, build the later one, and run
`node ocaml/js/compare-kernels.mjs /path/to/earlier/dist`.
That comparison measures numerical drift, not physical accuracy. The latter is
checked independently against the ephemeris fixtures.
