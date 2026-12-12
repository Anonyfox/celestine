# Lower-level chart calculations

A caller can resolve birth time once and use the same physical instant for
planet positions, houses and local sky coordinates. Chart assembly is a
separate consumer. These functions do no I/O.

```ts
import { asUT, resolveInstant } from 'celestine/time';
import { getSunPosition, observerAtInstant } from 'celestine/ephemeris';
import { housesAtInstant, cuspWidth } from 'celestine/houses';
import { eclipticToZodiac } from 'celestine/zodiac';

const instant = resolveInstant(asUT(2451545));
const site = { latitude: 52.52, longitude: 13.405 };
const sun = getSunPosition(instant.tt);
const placement = eclipticToZodiac(sun.longitude);
const houses = housesAtInstant(instant, site, 'placidus');
const firstHouseDegrees = cuspWidth(houses, 1);
const observe = observerAtInstant(instant, site);
const horizontal = [observe('Sun'), observe('Moon')];
```

| Owner | Contract |
| --- | --- |
| Time | `resolveInstant` and native `Time.instant` return UT, TT and ΔT in seconds. The default uses the library model. An explicit override, including zero, is shared by downstream calculations. JS also accepts a model callback. Civil input still requires the caller's UTC offset when local time is used. |
| Ephemeris | `observerAtInstant` and `Ephemeris.observer_at` share the rotating site and apparent epoch for multiple bodies. A topocentric position requires a physical body distance. |
| Houses | `housesAtInstant` and native `at_scales` take rotation from UT and mean obliquity from TT. Cusp widths follow the division's direction even in reversed polar rings. Houses are numbered 1–12. |
| Zodiac | Native `Zodiac.position` and JS `eclipticToZodiac` give a numeric placement and its formatted text. The scalar functions remain available for numerical callers. DMS output retains main's convention of capping rounded seconds at 59 within the minute. Decimal display rounds to hundredths. The twelve sign records and ten planets' dignities are independent of ephemeris coefficients. |
| Aspects | `aspectMatcher(config)` snapshots the configuration for repeated within-set and cross-set comparisons. `matching` returns every eligible rule in order of deviation, preserving configured order on ties. Native callers reuse `Aspects.config`. `indexAspects` groups existing edges by body and type without copying the edge records. Signed angles use +180° at an antipodal tie. |

## Verification

Run `npm --prefix ocaml/js test` with the opam environment active to check the
native kernels, ESM/CJS bindings, TS declarations, and the original Time and
Zodiac suites. The boundary tests cover the adjacent binary64 values around
97 signed cusps and both neighbors of all 3,000 decimal half-cent thresholds
in a sign. They also compare all twelve sign records and all 120 combinations
of planet and sign with main. The exact-degree case is checked where defined.
The custom-ΔT test advances TT by a whole day while leaving UT fixed so that
accidentally substituting the library default is easy to detect.

Run `node ocaml/js/bench-zodiac.mjs` to compare a clean build of local main,
the installed rewrite preview and native OCaml. The benchmark rotates the
three implementations over identical inputs and checks a checksum including
characters from each formatted result. Bundle measurements exercise the
published package exports through a neutral esbuild consumer with gzip level 9.

## Local performance

Apple arm64, native OCaml 5.4.1, main at `c71bcc7e9572`. Values are median
microseconds per workload. The native executable was timed alongside each Node
process, so its two samples also show host variability. The zodiac workload
reads both ends of each formatted string. The aspect workload computes pairs
and all seven pattern types over 21 bodies.

| Workload | Node 20 main | Node 20 rewrite | Native | Node 24 main | Node 24 rewrite | Native |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Full zodiac position | 0.1073 | 0.0772 | 0.0699 | 0.1709 | 0.1102 | 0.0962 |
| Aspects and patterns | 87.055 | 27.224 | 12.476 | 128.174 | 32.628 | 14.942 |
| All seven house systems | 4.971 | 1.560 | 0.921 | 5.107 | 1.580 | 0.943 |
| Ten ephemeris bodies, with speed | 76.194 | 22.813 | 12.883 | 77.114 | 25.068 | 13.717 |

The full Time, Zodiac, Aspects, Houses and Ephemeris subpaths measure 3,742,
3,351, 5,361, 3,605 and 51,729 bytes gzip respectively. A named Zodiac placement
import measures 1,685 bytes and a dignity import measures 2,146 bytes. These
are separate consumer bundles and their sizes should not be added together.

The aspect phase oracle recorded zero mismatches for the rewrite and 500 for
main across 1,750 cases. Across 10,920 ephemeris positions, longitude, latitude,
distance, speed and retrograde flags were unchanged from the preceding rewrite.
For the interpretation of cusp differences against Swiss Ephemeris and the
independent transit-time check that isolates the Swiss stopping threshold, see
[the Placidus investigation](HOUSES.md#why-placidus-differs-from-the-swiss-grid).

For repeated custom orb queries, reusing an aspect matcher took 80 ns versus
315 ns per query on Node 20 and 71 ns versus 279 ns on Node 24. Ten horizontal
positions at the same instant took 12.53 µs versus 23.24 µs on Node 20 and
11.67 µs versus 21.67 µs on Node 24 when sharing the observer. Both comparisons
exercise the same public rewrite outputs. Reproduce with
`node ocaml/js/bench-reuse.mjs`.
