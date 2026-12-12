# Planetary ephemeris

The [Earth observer measurements](EARTH-PERFORMANCE.md) cover standalone Neptune, ten-body queries and the first full catalog query in fresh processes. The [Neptune model audit](gen/neptune/README.md) and [catalog accuracy report](ACCURACY.md) give the astronomical references and their time spans. Earlier benchmark tables below describe the kernels measured at each stage.

## Harmonic phase foundation

The current OCaml kernel reduces a radian phase by a split multiple of π, then evaluates two degree-eight interpolants in the squared remainder. The uniform absolute error bound is 3.5 × 10⁻¹⁵ per component on |x| ≤ 2²⁰ radians, including separate and fused operations. The earlier Taylor kernel measured below used different coefficients. [Current kernel](lib/harmonics.ml) · [Proofs, independent checks and series bounds](../formal/Harmonics.md)

## Harmonic series performance

A Node 24 CPU profile of 50,000 ten-body evaluations with speeds attributed
1,595 samples to the VSOP series loop. The speed calculation still uses the
same epochs, step, light-time model and coefficients. The change is in how
the sine and cosine of a harmonic phase are evaluated.

`Harmonics` reduces the phase once when a term needs both sine and cosine.
For arguments up to 2²⁰ radians it subtracts a split value of π and evaluates
the Taylor polynomials on the reduced interval. The degree-20 cosine and
degree-21 sine use the ordinary reciprocal factorial coefficients. Larger
arguments go through the platform trigonometric functions. The code is shared
by native OCaml and Melange. There is no C stub, lookup table or mutable cache.
House geometry and inverse trigonometric functions keep their existing paths.

### Timings

Median µs per call on arm64 macOS. Native columns are wall time in the same
rounds as the corresponding Node version. Main was `c71bcc7e9572`.

| Speed enabled | Main 20 | Rewrite 20 | Previous native | Native | Main 24 | Rewrite 24 | Previous native | Native |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Mercury | 12.950 | 3.318 | 3.505 | 1.808 | 14.247 | 3.800 | 3.813 | 2.030 |
| Ten bodies | 84.775 | 25.196 | 28.185 | 14.130 | 73.145 | 22.359 | 24.940 | 12.332 |
| Full catalogue | 101.114 | 42.872 | 38.602 | 24.172 | 81.783 | 33.286 | 32.930 | 20.752 |

A separate interleaved comparison against the preceding JS rewrite used 64
dates. Both versions consumed longitude, latitude, distance, speed and the
retrograde flag. These runs measure the effect of this change separately
from earlier porting work.

| Workload | Previous Node 20 | Current Node 20 | Previous Node 24 | Current Node 24 |
| --- | ---: | ---: | ---: | ---: |
| Ten with speeds | 54.379 | 20.465 | 58.475 | 21.135 |
| Ten without speed | 31.325 | 11.117 | 32.864 | 11.176 |
| Mercury with speed | 6.747 | 3.054 | 7.309 | 3.309 |
| Solar-arc aspects | 40.379 | 28.788 | 44.515 | 34.941 |

### Accuracy

The same test program runs as native code and compiled JS. On 161,086 finite
angles the maximum absolute difference from platform trigonometry was
2.54e-16 native and 3.06e-16 JS. The grid exercises both sides of quadrant
boundaries, the reduction cutoff and the fallback. The cutoff is a numerical
implementation detail, not a change to the ephemeris date range.

Across 10,920 positions from the preceding rewrite, with all 21 bodies and
both nutation settings, the largest changes were 2.05e-10″ in longitude,
2.56e-11″ in latitude, 1.84e-7″/day in speed and 1.43e-14 AU in distance. No retrograde flags changed on this sample.
The Horizons tests remain the independent accuracy check. The maximum Mercury
ingress-speed error was 0.789″/day, with a 0.169″/day residual over 48
stations. The maximum lunar ingress-speed error was 2.934″/day.

### Bundle cost

| Neutral ESM import | Previous minified | Current minified | Previous gzip-9 | Current gzip-9 |
| --- | ---: | ---: | ---: | ---: |
| Sun position | 5,203 | 6,161 | 2,656 | 3,119 |
| Mercury position | 8,384 | 9,364 | 4,102 | 4,590 |
| Shared TT epoch | 80,225 | 81,928 | 47,574 | 48,302 |
| Complete ephemeris | 88,837 | 90,544 | 50,828 | 51,630 |

### Reproducing the measurements

Build with `npm --prefix ocaml/js run build` and
`dune build ocaml/bench/ephemeris_bench.exe`. To compare two rewrite builds,
save the first build's complete JS dist directory and native benchmark executable
before rebuilding. From the repository root, run the following with each
Node executable.

```sh
node ocaml/js/bench-ephemeris.mjs --speed-comparison --previous-native /absolute/path/to/earlier.exe
node ocaml/js/compare-kernels.mjs /absolute/path/to/earlier/dist
node ocaml/js/measure-ephemeris.mjs
```

The first benchmark reads main from Git. It interleaves main JS, current JS
and both native executables over 512 dates, consumes every output field and
keeps IPC outside the clocks. The second benchmark compares two JS builds
on the same process and separately measures numerical drift.

## Earlier measurements

The timings and sizes below record the module port. The [cross-module audit](OWNERSHIP.md) gives the later measurements after sharing calculations across callers.

`Celestine.Ephemeris` and `celestine/ephemeris` compute apparent geocentric
positions from a TT Julian date. The catalog contains 21 identifiers. The default
batch returns the same 18 identifiers in the same order as the TypeScript library.
The three additional choices are the true north node, true south node and true Lilith.
Earth supplies the heliocentric observer for planets and small bodies.

```ts
import { julianDate, toTT } from 'celestine/time';
import * as ephemeris from 'celestine/ephemeris';

const tt = toTT(julianDate(2026, 12, 9));
const chart = ephemeris.getAllPositions(tt);
const selected = ephemeris.getAllPositions(tt, ['Jupiter', 'Moon', 'TrueNorthNode']);
const mars = ephemeris.getPosition('Mars', tt, { includeNutation: true });
const pallas = ephemeris.getPallasPosition(tt);
```

```ocaml
open Celestine

let positions ut =
  let tt = Time.to_tt ut in
  let selected = Ephemeris.get_all_positions [| `Jupiter; `Moon; `TrueNorthNode |] tt in
  selected, Ephemeris.get_position `Pallas tt
```

The brand in TypeScript and the abstract OCaml type distinguish TT from UT.
Use `asTT` or `Time.tt_of_jd` for external dates already expressed in TT.
Longitude is in [0, 360) degrees, latitude in degrees, distance in AU and
longitude speed in degrees/day. Negative speed means retrograde. The default
frame uses the mean ecliptic/equinox of date. Set `includeNutation` for the
true equinox of date. Disabling speed gives zero speed and a false retrograde
flag for every body. Lunar points use zero for distance and latitude.

## Models

The seven VSOP87D planets share one evaluator with separate coefficient tables.
Earth's series and derivative are evaluated once for a batch. The Sun, planets,
Pluto and small bodies use the same apparent-position and centered-speed code.
A batch containing only lunar bodies skips Earth. The Moon evaluates the
longitude and distance terms together and differentiates the longitude series
at TT. The nodes and apogees share the Moon's fundamental arguments. Node and
apogee speed now follows the requested equinox.

Neptune uses a geometric fit to the planet centre, with a continuous return to the historical periodic orbit. See the [Neptune model and reference measurements](gen/neptune/README.md).

Chiron, Ceres, Pallas, Juno and Vesta use the original packed Chebyshev model
for observations inside its published 1800–2200 interval. Two adjoining
heliocentric fits extend the trajectory to approximately 1600–2500. Each
exterior segment shares its endpoint position and velocity with its neighbour.
A four-day smooth transition joins each model to its neighbour. Light-time and
speed samples independently select their geometric trajectory. Outside the
outer interval each body follows its endpoint osculating ellipse. Long-range
accuracy measurements apply only within the Horizons comparison interval.

A separate [one-state propagation experiment](bench/propagation/README.md)
compares this fit with a full gravitational integration for all five bodies.

## Accuracy

Maximum absolute angular errors on the repository's mean-frame Horizons position
fixtures. Both speed-enabled and position-only calls are checked. The suite also
compares true-frame positions, distances and the native, ESM, CJS and original
JS implementations. The samples span 1800–2200 for most planets. The Moon covers 1900–2100,
Pluto 1885–2099 and Chiron 1950–2050.

| Body | Epochs | Longitude (arcseconds) | Latitude (arcseconds) |
| --- | ---: | ---: | ---: |
| Sun | 123 | 0.3053 | 0.1483 |
| Moon | 123 | 7.5831 | 1.2849 |
| Mercury | 176 | 1.1189 | 0.7224 |
| Venus | 148 | 0.5791 | 0.4395 |
| Mars | 148 | 1.1727 | 0.6824 |
| Jupiter | 123 | 0.0098 | 0.0038 |
| Saturn | 123 | 0.0076 | 0.0028 |
| Uranus | 123 | 3.3424 | 0.6617 |
| Neptune | 123 | 0.0086 | 0.0041 |
| Pluto | 91 | 0.2126 | 0.1329 |
| Chiron | 123 | 0.4025 | 0.4377 |

The Jupiter and Saturn rows use airless apparent Horizons directions (quantity 45) rotated to mean ecliptic of date. Solar bending applies in both frames. The [body-centre measurements](APPROACHES.md#jupiter-and-saturn) cover the model interval, independent true-frame checks and event timing.

The position rows contain no velocities. For each of the ten classical bodies
the suite compares speed with longitude slopes at 12 independent Horizons
ingresses in both frames. The largest lunar error drops from 553.600″/day on
main to 2.934″/day using the instantaneous derivative. The planetary checks
also verify the direction change six hours either side of every one of the
160 station fixtures. Mercury has the largest measured station speed residual,
0.1693″/day.

The ordinary named and batch calls now use the fitted models on all these
held-out dates. The table gives maximum projected angular errors.

| Body | Held-out apparent positions | Maximum angular error |
| --- | ---: | ---: |
| Chiron | 560 | 0.73935″ |
| Ceres | 560 | 0.93135″ |
| Pallas | 560 | 0.78187″ |
| Juno | 560 | 0.83159″ |
| Vesta | 560 | 0.84681″ |

The small-body speed checks use parity with the fitted functions on main and separate position-only
evaluations around each held-out TT epoch. For the nodes, the 61 ERFA reference
epochs give maximum longitude errors of 0.1240″ (mean) and 1110.81″ (true).
Across the four Swiss Ephemeris lunar apogee examples, maximum longitude
differences are 0.11661° for mean Lilith and 22.24617° for true Lilith.
The latter is an inherited approximation.

## Shared astronomy and its consumers

Use `atTT(tt, options).position(body)` to sample different bodies with one Earth
calculation. A lunar-only epoch does not compute Earth. `getMoonPhase(tt)` returns
elongation and the Sun–Moon–Earth phase angle in degrees plus an illuminated
fraction in [0, 1]. `lunarOrbit(tt)` derives the ascending node and apogee from
three samples of the Moon's geocentric Cartesian state in the mean ecliptic of
date. Its maximum node error is 21.31″ across the 61 ERFA epochs. Its maximum
apogee difference is 0.06669° across the four Swiss examples. Those four dates
do not establish a bound over the full model interval. The legacy periodic
`TrueLilith` and true node retain their existing meaning and outputs.

`observeBody(body, tt, observer)` returns a topocentric equatorial vector and
distance in AU, geometric altitude and north-through-east azimuth in degrees.
Longitude is east-positive, latitude north-positive, and WGS84 elevation is in
metres. Refraction and terrain are excluded. The equinox correction uses TT and
Earth rotation uses UT. Obliquity nutation uses four leading terms. A lunar node
or apsis has no physical body distance for parallax.

| Module | Responsibility |
| --- | --- |
| Ephemeris | Physical positions and rates, frame rotations, observer projection, lunar geometry, model selection |
| Time | Civil and dynamical dates, ΔT, Earth rotation |
| Events and native Eclipse | Search for crossings, stations, lunar phases, seasons and greatest eclipses, local contacts and horizon visibility |
| Zodiac and Houses | Sign and degree, ascendant and midheaven |
| Chart | Ten-planet snapshot, angles and day/night lots |
| Progressions | Secondary, minor and tertiary symbolic dates, solar-arc directions, natal and progressed placements |

Events take inclusive TT bounds and return both TT and UT. A search splits at
each fitted-model boundary before bracketing a root. An angle skipped in a jump
cannot become a crossing. Sampling assumes less than half a turn and at most
one reversal per step. Eclipse contacts use a geometric centre horizon.
Chart snapshots convert one civil instant to TT. Progressions convert natal and
symbolic UT dates separately. Solar arcs preserve the natal Moon–Sun geometry.

The integration suite in `ocaml/js/astronomy.test.mjs` compares all 9,945 USNO
principal phases and 804 seasons from 1900–2100 in UT. Maximum differences are
59.66 s and 42.48 s respectively, including reference rounding to the minute.
All 14 NASA eclipses for 2026–2028 match type, with maximum TT difference
10.83 s. Maximum difference on the published city contact and maximum times
for the August 2026 solar eclipse is 39.32 s. The suite also checks both frames
of the Horizons event fixtures, stationary longitudes, and the 208 ERFA house
angle samples. The chart and progression entry points are astronomy consumers
in the rewrite preview. They do not yet implement the entire legacy chart or
progression presentation APIs.

## Package size

| ESM consumer | Minified bytes | Gzip-9 bytes | Existing gzip limit |
| --- | ---: | ---: | ---: |
| Sun position | 5,384 | 2,668 | 2,669 |
| Mercury position | 8,509 | 4,089 | 4,104 |
| Shared epoch | 80,757 | 47,582 | 47,582 |
| Complete ephemeris | 89,543 | 51,011 | 51,011 |

The old epoch exposed only Sun and Mercury. Selecting a body by name at runtime
now includes the 21-body catalog and its fitted coefficients. The full namespace
also includes observer/time-scale and lunar geometry. The rewrite preview caps both expanded entries
at the measured minified and gzip sizes shown above. The single-body limits are unchanged. Run
`node ocaml/js/measure-ephemeris.mjs` to measure all four even when the size gate
stops on the first failure.

## Original catalog timing baseline

Apple M5, macOS arm64, native OCaml 5.4.1. Node 20.20.2 and 24.14.1 each
ran against the same main commit, `c71bcc7e9572`. Values are median wall
microseconds per call, with all returned fields consumed. The benchmark warms
and calibrates each implementation, cycles through 512 distinct dates spanning
400 years, and rotates timing order across 12 rounds. The native worker times
computation inside the process. JS batches return a Map and native batches
return an array in input order. These timings exclude module loading.

| Workload | Speed | Node 20 main | Rewrite | Native | Node 24 main | Rewrite | Native |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Moon | off | 5.578 | 4.786 | 1.973 | 5.704 | 5.021 | 2.074 |
| Moon | on | 7.321 | 4.953 | 2.051 | 7.757 | 5.257 | 2.226 |
| Mars | off | 11.656 | 10.206 | 4.087 | 11.252 | 9.810 | 3.953 |
| Mars | on | 20.835 | 15.931 | 6.189 | 18.744 | 14.305 | 5.864 |
| Pluto | off | 5.039 | 4.760 | 1.862 | 5.078 | 4.389 | 1.832 |
| Pluto | on | 10.222 | 7.535 | 2.979 | 10.836 | 7.759 | 3.090 |
| Chiron | off | 4.208 | 4.133 | 1.971 | 4.298 | 3.966 | 2.025 |
| Chiron | on | 8.912 | 6.818 | 3.233 | 8.929 | 6.662 | 3.284 |
| Pallas | off | 4.447 | 4.379 | 2.058 | 4.287 | 4.016 | 2.035 |
| Pallas | on | 9.176 | 7.161 | 3.302 | 8.920 | 6.856 | 3.370 |
| 10 classical bodies | off | 44.114 | 36.733 | 15.273 | 42.641 | 36.020 | 15.541 |
| 10 classical bodies | on | 71.253 | 56.486 | 23.262 | 70.622 | 55.383 | 24.002 |
| All 21 identifiers | off | 50.868 | 43.912 | 19.812 | 50.425 | 43.825 | 20.182 |
| All 21 identifiers | on | 82.651 | 70.066 | 31.842 | 80.947 | 67.039 | 32.416 |

## Integrated rewrite timings

Same hardware, main commit, calibrated catalog benchmark and units as above. The
station benchmark measures the complete 180-day Mercury search in milliseconds.
It cycles through the same 30 windows as the root guard, verifies event counts
and main/rewrite root agreement first, then rotates all three implementations
through 12 rounds. Native times are wall time per call.

| Workload | Main Node 20 | Rewrite Node 20 | Native in that run | Main Node 24 | Rewrite Node 24 | Native in that run |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 10 bodies, speed off (µs) | 49.768 | 42.470 | 17.598 | 43.977 | 37.115 | 15.920 |
| 10 bodies, speed on (µs) | 96.400 | 74.494 | 31.671 | 71.634 | 55.655 | 24.607 |
| 21 bodies, speed off (µs) | 64.883 | 57.903 | 25.919 | 52.091 | 45.718 | 21.099 |
| 21 bodies, speed on (µs) | 106.173 | 92.074 | 41.414 | 82.122 | 68.021 | 33.529 |
| 180-day Mercury scan (ms) | 1.165 | 0.750 | 0.276 | 1.055 | 0.703 | 0.294 |

The initial bisection-only rewrite took 1.189 ms on Node 20 and 1.021 ms on
Node 24. A bracketed secant step alternating with bisection reduced repeated
rate evaluations. An exploratory range-only light-time calculation remains in
the small-body path. The equivalent VSOP change was discarded because it
exceeded the Mercury import budget. In a separate Node 24 CPU profile of 2,000
Mercury scans, series values and derivatives accounted for most samples.

The Swiss comparison can also run independently of the committed fixtures.
Across 2,001 dates spanning 1900–2100, maximum/RMS differences from Moshier
geometric, mean-of-date osculating apogees were 28.6664°/12.4239° for the
legacy periodic model and 0.22741°/0.04883° for the state-derived result. The
corresponding node maxima were 0.36070° and 0.01248°. The velocity calculation
neglects frame drift across its 173-second stencil. Accounting for that drift
in a trial improved apogee RMS slightly but worsened both the worst sampled
error and the four-date regression. The trial was discarded.

## Reproduce

From the repository root with OCaml, Dune, Melange and npm development
dependencies installed:

```sh
npm run build
npm --prefix ocaml/js test
dune build -p celestine @install @runtest
node ocaml/js/size-ephemeris.mjs --main
node ocaml/js/bench-ephemeris.mjs --catalog
node ocaml/js/bench-scan.mjs
uv run --python 3.11 --with pyswisseph==2.10.3.2 node ocaml/js/compare-lunar-orbit.mjs
```

Use the desired Node executable for each benchmark run. It builds the baseline
from the local main ref in isolation and prints the commit hash, Node version,
wall time, native process CPU time and paired JS time ratios.

## Historical Pluto

The Meeus series was designed for 1885–2099. At the 1879 Ulm birth epoch
(JD 2407422.9513410944 TT), the old analytic orbit was already 47.215″ ahead
of the geometric heliocentric J2000 longitude from [JPL Horizons](https://ssd.jpl.nasa.gov/horizons/).
This isolates the error before light time, precession, Earth subtraction or
chart construction. The original 47.166″ was a difference from Swiss Moshier,
which itself differs from Horizons by 0.363″ at this epoch.

The historical extension fits the difference in **heliocentric** longitude,
latitude and distance at 192 Chebyshev nodes to the DE441 Pluto system
barycentre. The smooth barycentre represents the long-period orbit. The
verification target is physical Pluto (999), so the remaining errors include
the displacement and velocity of Pluto around that barycentre. The package
uses its existing apparent-position pipeline on the corrected orbit.
The training set contains no natal inputs or geocentric apparent positions.

The fit is fully applied from about 1800 to 1884. Smooth transitions over five
years at the early edge and one year at the late edge retain continuous
positions and velocities. Outside the correction interval (instantaneous
heliocentric evaluation JD 2376674–2409542), the original orbit is unchanged.
There is no new precision claim earlier than 1800 or after 2099.

| Measurement | Previous rewrite | Corrected rewrite |
| --- | ---: | ---: |
| Ulm longitude, degrees | 54.734322512 | 54.721332449 |
| Ulm longitude error vs Horizons (54.721321598°) | 46.8033″ | 0.0391″ |
| Ulm longitude error vs Swiss (54.721220733°) | 47.1664″ | 0.4022″ |
| Worst longitude error over 87 historical checks | 2014.2374″ | 1.0246″ |
| Worst latitude error | 485.1001″ | 0.1629″ |
| Worst distance error | 0.117430 AU | 0.000270 AU |
| Worst longitude speed error | 0.8078″/day | 0.0649″/day |

See the [fixture notes](test/natal/README.md) for reproduction. Both native
and JS check the held-out epochs and continuity at the transition edges.
The coefficient evaluator is shared with the existing fitted small-body
models. Their integer tables now use a more compact lossless encoding.
Across 4,000 comparisons their JS position records were bit-for-bit unchanged.
The entire ephemeris measures 89,913 bytes minified / 51,576 gzip. The ten-body
with-speed Node 24 benchmark took 17.892 µs before and 17.955 µs after,
with native wall medians of 10.235 and 10.302 µs on the same host.

The [barycentric comparison](BARYCENTRIC.md) covers the Venus and Mars implementation and the preceding Saturn orbit, the geometric diagnosis and the before/after costs.

[The barycentric evaluator measurements](BARYCENTRIC-PERFORMANCE.md) cover warm calls, first use, bundle sizes and comparison with the retained Fourier series.
