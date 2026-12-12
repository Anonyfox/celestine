# Progressed charts and exact timing

A progressed chart maps a target date onto a symbolic date. The two dates run
at different rates. Birth, target, symbolic dates and house rotation use UT.
Ephemeris positions use symbolic TT and the mean ecliptic and equinox of date.

| Method | Symbolic days per 365.25 target days | Placement |
| --- | ---: | --- |
| Secondary | 1 | Body at the symbolic epoch |
| Minor | 27.321582 | Body at the symbolic epoch |
| Tertiary | 12 | Body at the symbolic epoch |
| SolarArc | 1 | Natal longitude plus the secondary Sun's displacement |

Dates before birth use the same signed mapping. The reported solar arc is
normalized into [0°, 360°). It does not count whole revolutions. A common arc
preserves the natal Moon–Sun separation. Solar-arc placement speed equals the
directed Sun's speed, including for a body that was retrograde at birth.

```ts
import { asUT } from 'celestine/time'
import { prepareProgression } from 'celestine/progressions'
import { findProgressedAspectTimes } from 'celestine/events'

const birth = asUT(2451545)
const site = { latitude: 48, longitude: 10 }
const at = prepareProgression(birth, site, { method: 'Secondary' })
const chart = at(asUT(2462502.5))
const exacts = findProgressedAspectTimes('Secondary', birth,
  { moving: 'Moon', target: { longitude: chart.planets[0].position.natalLongitude }, aspect: 90 },
  { start: asUT(2462502.5), end: asUT(2462867.5) })
```

Use `calculateProgression(birth, target, site, options)` for a single chart.
Native OCaml exposes `Progressions.chart`, `Progressions.prepare` and
`Events.progressed_aspect_times`. A prepared chart saves the natal ephemeris
and house division for one site and selection of bodies. Results can be mutated
by the caller without affecting subsequent calculations.

Both chart paths return the requested placements (Sun through Pluto by default),
zodiac formatting, natal house numbers, geometric angles, the natal division,
Moon phase, and aspects to natal and between progressed bodies. The default
angle policy rotates the natal angles by the secondary Sun's arc, including for
minor and tertiary charts. Select `angleMethod: 'symbolic-time'` to rotate the
Earth at the method's own symbolic UT. House numbers always refer to the natal
division. All seven systems keep their usual polar behavior.

Use `degreesPerSymbolicDay` for motion at the symbolic TT epoch and
`degreesPerTargetDay` for the rate at which the chart changes with the target
UT date. They replace the ambiguous rewrite field `longitudeSpeed`.

Events owns searches. A body name as target means a second progressed body.
A fixed longitude can represent any natal placement or angle. Exact hits in
[start, end) carry both target UT and symbolic TT. A pair of solar-arc bodies
has constant separation, so it has no isolated crossings. The API returns an
empty array for such a pair. This interface covers exact hits only.

## Independent checks

The [Swiss generator](test/progressions/reference.py) uses Moshier positions
and speeds and Swiss geometric angles with nutation disabled. Three birth and
target pairs include a pre-birth date and a fractional year. Each runs all
four methods and both angle policies. Native and generated JS are checked
against the same data. The separate [accuracy audit](js/audit-progressions.mjs)
compares the seven bodies returned by both public chart APIs.

| Worst error | Main | Rewrite |
| --- | ---: | ---: |
| Longitude, seven common bodies | 39.7984″ | 1.6144″ |
| Longitude, all ten rewrite bodies | — | 2.2523″ |
| Ascendant or MC | 178.051° | 0.3927″ |
| Symbolic longitude speed, ten bodies | — | 0.7561″/day |

Main's progression code passes a Julian date as the GMST argument of
`localSiderealTime`. The rewrite obtains both axes through Houses. The time
functions separately map UT to TT before evaluating the ephemeris. These
numbers are fixture maxima, not bounds on every date.

Independent Horizons fixtures exercise the three passes of Mercury against
both a fixed target and a moving target. The maximum errors against the published crossings are now 5.711 symbolic
seconds for the fixed target and 4.707 for the moving target. The separate
[Mercury–Saturn audit](MERCURY-SATURN.md) evaluates each clock against the
raw Horizons longitudes. One symbolic minute spans about six target hours in
secondary progression. Endpoint ownership is tested separately for all four
methods. Run `npm --prefix ocaml/js test` for these checks and the native suite.

## End-to-end cost

Run `node ocaml/js/bench-progressions.mjs` with the desired Node version.
The benchmark archives main at `c71bcc7e9572` and times complete chart calls
for the same seven bodies (Sun through Saturn), solar-arc angles and both
aspect relations. One birth is paired with January 1 targets from 2001 through
2064. Entries are median microseconds per chart over ten interleaved rounds
after warmup. The native worker times its own computation. Prepared timings
exclude setup. Main accepts calendar inputs and constructs its legacy summary.
The rewrite accepts UT inputs and supplies the natal division and house numbers.
These are public workload timings. They include those API differences.

| Node | Method | Main JS | Rewrite JS | Native | Prepared JS | Prepared native |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| 20 | Secondary | 694.84 | 102.20 | 61.75 | 53.74 | 32.43 |
| 20 | Minor | 651.76 | 86.74 | 61.18 | 49.58 | 31.60 |
| 20 | Tertiary | 643.46 | 88.36 | 59.29 | 49.65 | 31.58 |
| 20 | SolarArc | 320.93 | 57.35 | 34.31 | 11.83 | 4.23 |
| 24 | Secondary | 460.28 | 83.53 | 54.05 | 45.13 | 28.99 |
| 24 | Minor | 452.68 | 77.31 | 51.83 | 42.41 | 27.31 |
| 24 | Tertiary | 444.08 | 73.64 | 49.75 | 41.20 | 26.61 |
| 24 | SolarArc | 187.65 | 40.83 | 26.50 | 8.22 | 3.27 |

| Browser import | Main minified / gzip bytes | Rewrite minified / gzip bytes |
| --- | ---: | ---: |
| Complete progressions subpath | 71,111 / 29,007 | 161,367 / 106,943 |
| calculateProgression | 58,427 / 25,389 | 159,958 / 106,367 |
| findProgressedAspectTimes | — | 157,263 / 104,037 |

These are standalone neutral-platform ESM bundles with gzip level 9. They
include the astronomy dependencies they reach. Adding the progressed search
while removing generic comparisons from the event path reduced the complete
rewrite events import from 110,820 to 110,490 gzip bytes, then to 110,337 with the ephemeris update. Legacy narrative
reports and convenience wrappers are outside the numerical chart interface.

## Timing exact events

Use Events for searches and Progressions for date conversion and instantaneous charts.
`findProgressedSignIngresses(method, birthUT, body, {start, end})` returns the
zero-based sign entered, including the preceding sign when a body crosses
retrograde. `findProgressedLunarPhases(method, birthUT, {start, end})` returns
the oriented Moon minus Sun angle in degrees (0 new, 90 first quarter, 180
full, 270 last quarter). A solar arc rotates both bodies equally, so it has
no isolated lunar phase. A solar-arc body can still enter a new sign.

Both endpoints are target UT. A hit at the start is included and one at the end
is excluded. Each hit supplies both `targetUT` and `symbolicTT`. For a return,
pass the actual natal longitude as the fixed target of `findProgressedAspectTimes`
at angle zero. To project another symbolic TT event, convert it to UT first,
then call `progressions.targetDate(method, birthUT, symbolicUT)`.

[Independent reference checks, timing differences and benchmarks](PROGRESSED-EVENT-MEASUREMENTS.md)

### Accuracy in symbolic and target time

Over six returns from two births, a separate target-time bisection of the
instantaneous placements agrees within 0.0075 target seconds. Against fresh
JPL Horizons longitudes, the worst of those six differs by 0.8525 symbolic
seconds, or 5.19 secondary target minutes. Across 64 stored lunar phases the
largest difference is 3.060 symbolic seconds, or 18.63 secondary target minutes.
These comparisons measure different things. Bisection checks the search and
mapping, whereas Horizons also exercises the ephemeris and frame conversion.

A slow Pluto crossing illustrates how errors grow in secondary target time.
At JD 2475842.273605928 TT the previous model was 49.43 target days late
against fresh Horizons. The [DE440 refit](gen/pluto/README.md) reduces that
to about 380.5 symbolic seconds, or 1.61 secondary target days.

At the Neptune ingress near JD 2485583.217 TT, the old orbit was 2.657″ off.
Two independent Horizons queries use different frame conventions. Against
light-time and stellar-aberration corrected vectors in the catalog’s mean
frame, the crossing went from 2,393.98 symbolic seconds late to 2.40 seconds
early, or 14.6 minutes early in secondary target time. Against the observer
longitude conversion used by the stored events, it went from 2,495.16 seconds
late to 98.77 seconds late, or from 10.548 target days to 10.02 target hours.
The 101-second difference between the fresh reference crossings matters at
this low angular speed. The maximum over all 12 stored Neptune ingresses is
now 116.01 symbolic seconds. See the [Neptune audit](gen/neptune/README.md)
and [kernel benchmarks](NEPTUNE-PERFORMANCE.md).

## Progressed angle events

Use Events for exact natal aspects and sign ingresses of the ascendant, midheaven,
descendant and imum coeli. The site is the birth location in degrees north and east.
The longitude of the fixed natal point can come from any chart placement. Both
aspect branches are searched. Conjunction and opposition each have one branch.

```ts
import { asUT } from 'celestine/time'
import { findProgressedAngleAspectTimes, findProgressedAngleIngresses } from 'celestine/events'

const birth = asUT(2451545)
const interval = { start: birth, end: asUT(2451910.25) }
const q = { latitude: 78, longitude: 18, axis: 'ascendant', angleMethod: 'symbolic-time' } as const
const ingresses = findProgressedAngleIngresses('Secondary', birth, q, interval)
const squares = findProgressedAngleAspectTimes('Secondary', birth, {
  ...q, natalLongitude: 45, aspect: 'square',
}, interval)
```

OCaml exposes `Events.progressed_angle_ingresses` and `Events.progressed_angle_aspects`.
A result belongs to the half-open interval containing its **target UT**. Its
**symbolic TT** follows the requested progression method. Under the solar-arc
angle policy, every axis rotates by the **secondary** Sun's displacement,
including for minor and tertiary charts. Under symbolic time, Houses supplies
the sidereal geometry at the method's symbolic epoch. An ingress reports the
zero-based sign entered and the direction of motion. Exact aspects can also
report a stationary touch, with `retrograde = false`.

The polar Ascendant can reverse. The solver searches the directed ecliptic
longitude on each sidereal turn and resolves both flanks of a near-tangent
crossing. At exact horizon–ecliptic coincidence the ASC/DSC direction is
undefined, while MC/IC remain defined. The site must be strictly between the
geographic poles. These angles have the same geometric convention as the
progressed chart, independent of its house system.

### Accuracy

The Swiss Moshier fixture covers all four axes and progression clocks, both
angle policies, both polar hemispheres, a pre-birth interval, a grazing pair
and an unreachable longitude. Its generator uses Swiss mean house angles and
the Swiss Sun. At polar latitudes it selects the geometric intersection from
the two antipodes of the Swiss cusp. It samples forward positions and bisects
crossings independently of the inverse sidereal solver. All 75 hits in 19
queries matched in count, order, direction and entered sign where applicable
on generated JS and native OCaml. Tests also partition windows at the returned
instant, check a stationary touch and check the exact natal epoch.

| Largest absolute difference from Swiss | Target UT | Requested symbolic TT | Angle at Swiss epoch |
| --- | ---: | ---: | ---: |
| Symbolic time, ordinary crossings | 8.465 s | 0.0248 s | 0.0721″ |
| Symbolic time, polar grazing pair | 226.06 s | 0.622 s | 0.0597″ |
| Solar arc | 1,039.58 s | 77.729 s | 0.1178″ |

The table shows separate column maxima. The solar-arc maximum is a minor
progressed DSC ingress. Its target difference corresponds to **2.85 seconds on
the secondary Sun clock**. Re-evaluating the rewrite's own progressed chart
at every returned instant gave a maximum residual of **0.000328″**. That
check isolates root accuracy from differences in the underlying angles and
clocks. Near a turning point, a small angular difference can span appreciable
time.

### Performance and size

Seven interleaved calibrated trials, median microseconds per complete search,
at 78° N, 18° E. Main (`c71bcc7e9572`) has no equivalent search. Its control
uses public GMST, obliquity, Houses and Sun functions with a bracketed secant
search. Its high-level progressed-angle helper passes JD to a function expecting
sidereal degrees. The control explicitly converts UT to GMST for rotation and
to TT for obliquity and the Sun. All three lanes check hit counts, and the
benchmark checks epochs against the control and checksums across backends.

| Secondary progression workload | Hits | Main Node 20 | Rewrite Node 20 | Main Node 24 | Rewrite Node 24 | Native in 20 / 24 runs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Solar-arc ASC ingresses, 85 target years | 3 | 103.33 | 36.41 | 159.94 | 65.00 | 17.80 / 26.52 |
| Symbolic MC ingresses, 1.05 target years | 13 | 39.95 | 20.40 | 35.59 | 17.92 | 18.65 / 11.68 |
| Symbolic ASC ingresses, same window | 7 | 45.38 | 26.27 | 44.28 | 21.04 | 15.12 / 13.68 |
| Symbolic ASC exact natal aspects, same window | 5 | 29.40 | 8.34 | 23.46 | 6.32 | 4.98 / 4.54 |

The native column uses the same release binary in each Node-driven run. The
full browser Events import measures **206,024 minified / 132,394 gzip-9 bytes**.
The previous full cap was 202,059 / 130,904. The previous exports together now
measure 201,875 / 130,844. Standalone angle ingresses measure 24,494 / 10,826
and angle aspects 25,024 / 11,017. Neither angle entry point needs the planetary
catalogue.

From the repository root, run the fixture generator, tests, and measurements with:

```sh
uv run --with pyswisseph==2.10.3.2 python ocaml/test/progressions/angle_reference.py
npm --prefix ocaml/js run build
ANGLE_AUDIT=1 node --test ocaml/js/progressed-angles.test.mjs
dir="$PWD/.cache/progressed-angle/release"
dune build --build-dir "$dir" --profile release ocaml/bench/progressed_angle_bench.exe
node ocaml/js/bench-progressed-angles.mjs "$dir/default/ocaml/bench/progressed_angle_bench.exe"
npm --prefix ocaml/js run size:events
```

### Southern Descendant solar-arc audit

At 78° S, 18° E, with birth JD 2451545 UT, Swiss puts the Capricorn
crossing at target JD 2480435.0099115213 UT. The secondary Sun has moved
for just 79.0965363765 days. Near this crossing its speed is 0.99292°/day.
One arcsecond in the angle therefore corresponds to about 8,829 seconds
on the target clock. Positive timing errors below mean late.

| Source at the Swiss crossing | Previous angular error | Previous target seconds | New angular error | New target seconds |
|---|---:|---:|---:|---:|
| Natal geometric DSC | −0.016518″ | +145.83 | −0.016518″ | +145.83 |
| Change in solar longitude since birth | −0.101235″ | +893.76 | +0.021898″ | −193.32 |
| Actual crossing minus Swiss | | +1,039.58 | | −47.51 |

Swiss reproduces the natal DSC to within 0.000001″ when given the library’s
GMST82 sidereal angle and IAU 1980 mean obliquity. In the previous solar
model, the longitude errors at birth and at the progressed epoch were
+0.102420″ and +0.001184″. Their difference enters the solar arc. The
replacement evaluates additional VSOP87D Earth longitude and latitude terms,
applies the FK5 conversion and uses radius-dependent solar aberration.
The independent DE440 apparent displacement in the modern mean frame exceeds
Swiss Moshier’s by 0.05343″ here. Against DE440 the rewrite displacement
error improved from −0.15467″ to −0.03153″. Both references and the
same-frame Swiss Houses comparison can be regenerated with
[solar_arc_reference.py](test/progressions/solar_arc_reference.py).

| Southern DSC ingress | Previous target error | New target error |
|---|---:|---:|
| Scorpio | +191.39 s | +290.36 s |
| Sagittarius | +698.92 s | +82.26 s |
| Capricorn | +1,039.58 s | −47.51 s |

Across all 75 fixture hits the maximum Swiss timing difference fell to
990.00 target seconds (a northern ASC aspect). The maximum angular difference
at the Swiss epochs fell from 0.11776″ to 0.11246″. The maximum root residual
at the rewrite epochs remained below 0.000328″. Across 123 Horizons epochs
the maximum mean solar longitude error fell from 0.30530″ to 0.08803″,
true longitude from 0.37407″ to 0.16380″ and mean latitude from 0.14828″
to 0.02380″.

The following medians supersede the earlier timing table. Each cell gives
microseconds per complete call on Node 20.20.2 / 24.14.1 on Darwin arm64.
The native columns show the release binary in the two interleaved runs.
Main uses the public-function control described above for searches.

| Workload | Main JS | Previous JS | New JS | Previous native | New native |
|---|---:|---:|---:|---:|---:|
| Solar-arc ingresses, 3 hits | 50.00 / 52.22 | 18.68 / 19.68 | 37.04 / 39.73 | 9.87 / 10.59 | 15.66 / 16.66 |
| Symbolic MC ingresses, 13 hits | 18.11 / 16.38 | 7.32 / 7.37 | 7.27 / 7.30 | 5.22 / 5.57 | 5.14 / 5.35 |
| Symbolic ASC ingresses, 7 hits | 17.60 / 16.89 | 7.88 / 8.24 | 8.12 / 8.16 | 5.85 / 6.29 | 5.81 / 6.30 |
| Symbolic ASC aspects, 5 hits | 12.13 / 11.01 | 2.80 / 2.69 | 2.84 / 2.68 | 2.00 / 2.00 | 1.98 / 2.01 |
| Sun, position | 2.951 / 3.111 | 0.926 / 1.047 | 1.743 / 1.988 | 0.429 / 0.461 | 0.768 / 0.822 |
| Sun, with speed | 6.439 / 6.367 | 1.672 / 1.714 | 2.647 / 2.837 | 0.588 / 0.603 | 0.951 / 0.999 |
| Ten bodies, positions | 35.491 / 37.343 | 17.140 / 16.416 | 19.202 / 18.919 | 10.375 / 10.349 | 11.363 / 11.418 |
| Ten bodies, with speeds | 57.607 / 58.600 | 22.059 / 21.598 | 25.346 / 25.081 | 12.545 / 13.279 | 13.699 / 14.521 |

Full Events measures 216,784 minified / 138,355 gzip bytes, an increase of
5,961 gzip bytes. Angle ingresses alone measure 31,671 / 14,598 bytes.

### Solar-arc search profile

V8 precise coverage of the three-ingress workload showed 16 complete Sun
positions and four root solves both before and after the solar accuracy change.
The fixed grid extended past the requested window. The physical improvement
raised the inner harmonic count from 3,008 to 6,032. A separate Node 24 CPU
profile of 80,000 accurate-model searches attributed 2,349 of 2,503 samples
to harmonic evaluation. The new implementation visits 2,500 harmonics in
three longitude-and-rate evaluations and seven longitude-only evaluations
(including birth). It only evaluates latitude for consumers requesting a
position.

The solar generator bounds every retained harmonic and its derivative,
including radius-dependent aberration, on the whole modern search interval.
The maximum deviation from a linear orbit is bounded by 1.983261° and the
speed by 0.95097–1.02033°/day. The interval therefore identifies every
candidate revolution. A seed from the dominant periodic term is refined
with the full apparent longitude until the root is resolved at JD precision.
All methods retain the target-clock half-open filter. Windows spanning the
limits use the generic search on the historical or future portion.

No event date or observer site enters coefficient selection. The coefficient
generator selects VSOP87D terms by amplitude, then bounds the decimal precision
needed for the phase and frequency of each retained term. Its summed bound
on longitude change from the earlier serialization is 0.000000684″ for
|τ| ≤ 1 Julian millennium. This bounds storage error relative to the prior
series. Absolute model error is independently measured.

The [stratified DE440 comparison](gen/accuracy/solar_holdout.py) samples 4,096
epochs across 1800–2200, using independent apparent geocentric directions
rotated into the catalogue’s mean-of-date convention. Before and after,
maximum longitude error was 0.113743″ and RMS was 0.034558″. Maximum latitude
error was 0.025808″. The largest before/after differences were 0.00000016″
in longitude and 0.00000008″ in latitude. The 123 Horizons mean/true longitude
maxima remain 0.088023″ / 0.163795″. A separate public-API bisection checks
the complete crossing sequence across both model boundaries and over multiple
revolutions.

Median µs per complete call on arm64 Darwin, Node 20.20.2 / 24.14.1.
Both native columns use the release profile. The main search control and
interleaved benchmark protocol are described above.

| Workload | Main JS | Previous accurate JS | New JS | Previous native | New native |
|---|---:|---:|---:|---:|---:|
| Solar-arc ingresses, 3 hits | 51.79 / 52.81 | 37.37 / 41.24 | 13.09 / 13.95 | 15.72 / 16.80 | 6.05 / 6.41 |
| Symbolic MC ingresses, 13 hits | 20.68 / 15.66 | 7.50 / 6.95 | 7.47 / 6.92 | 5.21 / 5.23 | 5.19 / 5.23 |
| Symbolic ASC ingresses, 7 hits | 19.31 / 15.84 | 8.20 / 7.72 | 8.13 / 7.67 | 5.86 / 5.93 | 5.89 / 5.87 |
| Symbolic ASC aspects, 5 hits | 13.84 / 10.88 | 2.95 / 2.69 | 2.91 / 2.72 | 2.03 / 2.00 | 2.01 / 2.01 |
| Sun, position | 3.199 / 3.094 | 1.837 / 1.926 | 1.726 / 1.933 | 0.799 / 0.798 | 0.808 / 0.822 |
| Sun, with speed | 6.646 / 6.611 | 2.761 / 2.881 | 2.691 / 2.869 | 0.996 / 1.024 | 1.001 / 0.989 |
| Ten bodies, positions | 37.637 / 37.524 | 20.654 / 19.610 | 19.571 / 19.747 | 11.382 / 12.119 | 11.543 / 11.964 |
| Ten bodies, with speeds | 59.401 / 57.903 | 26.193 / 25.027 | 26.257 / 24.809 | 14.622 / 14.139 | 14.349 / 13.908 |

Full Events now measures 216,542 minified / 138,318 gzip bytes. Angle
ingresses alone measure 27,286 minified and at most 12,589 gzip bytes.
Standalone Sun measures 12,115 / 6,195 bytes.

A second interleaved comparison used the saved rewrite from before the
solar accuracy correction. On Node 20 the new search took 13.75 µs versus
20.40 µs for that version, and native took 6.44 versus 10.70 µs. On Node
24 it took 15.09 versus 21.22 µs, and native took 6.69 versus 11.40 µs.
