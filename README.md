# Celestine

[![npm version](https://img.shields.io/npm/v/celestine.svg?style=flat-square)](https://www.npmjs.com/package/celestine)
[![npm downloads](https://img.shields.io/npm/dm/celestine.svg?style=flat-square)](https://www.npmjs.com/package/celestine)
[![CI](https://img.shields.io/github/actions/workflow/status/Anonyfox/celestine/ci.yml?branch=main&label=CI&style=flat-square)](https://github.com/Anonyfox/celestine/actions/workflows/ci.yml)
[![Documentation](https://img.shields.io/badge/docs-live-brightgreen?style=flat-square)](https://anonyfox.github.io/celestine)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg?style=flat-square)](https://opensource.org/licenses/MIT)
[![Node.js](https://img.shields.io/badge/Node.js-%3E%3D20-green?style=flat-square&logo=node.js)](https://nodejs.org/)
[![Live Demo](https://img.shields.io/badge/demo-cosmolytic.com-7c3aed?style=flat-square)](https://cosmolytic.com)

Astrology and astronomy engine for charts, houses, aspects, transits, stations,
progressions, eclipses, rise and set times, and other events. MIT licensed, zero
runtime dependencies, TypeScript declarations included, and the same results in
browsers and Node (≥ 20).

Used by [Cosmolytic](https://cosmolytic.com).

[![Celestine chart wheel and computed planetary positions animating through dates](https://raw.githubusercontent.com/Anonyfox/celestine/main/assets/demo.gif)](https://anonyfox.github.io/celestine/examples/browser-natal-chart.html)

Explore the [interactive chart demo](https://anonyfox.github.io/celestine/examples/browser-natal-chart.html): change the moment or play through the planets’ motion.

## How it is built

Since 0.10.0 the engine is written in OCaml and compiled to JavaScript with
[Melange](https://melange.re). Each module follows a formal specification in Lean 4
([`formal/`](formal/README.md)):

- **Derived, not copied.** The ephemeris comes from a numerical integration of the
  solar system (Newtonian N-body with leading relativistic terms) started from measured
  physical constants and one initial state. Its series are derived from that solution
  at build time. No VSOP87, ELP or other third-party coefficient table ships; those
  theories serve only as checks. Precession, nutation and sidereal time are derived from
  the same model.
- **Proven formulas.** The Lean spec states the formulas and algorithms the engine
  uses and proves their properties: identities between the textbook and the fast
  forms, error bounds of approximations, convergence of solvers, and the step bounds
  that guarantee event searches miss no event. It has 264 theorems on the laws of
  the real numbers and no Mathlib dependency.
- **Tested, not proven: the floating-point code.** The OCaml and JavaScript
  implementations are checked against the spec's bounds and against external references
  (JPL Horizons, NASA's eclipse canon, USNO, ERFA). A proof that the compiled
  floating-point code refines the spec is not part of this release.

[`ocaml/docs/`](ocaml/docs) has one page per module with formulas, Lean names and
measurements.

## Installation

```sh
npm install celestine
```

The engine is also an OCaml library, native or for your own Melange build: the opam package
`celestine` (OCaml ≥ 5.3). Until it is in opam-repository, pin it from GitHub:

```sh
opam pin add celestine https://github.com/Anonyfox/celestine.git
```

```ocaml
open Celestine

let () =
  let jd = Delta_t.to_tt (Calendar.julian_date 2000.0 1.0 1.0 12.0 0.0 0.0 0.0) in
  let sun = Ephemeris.position Ephemeris.Sun jd in
  print_endline (Zodiac.ecliptic_to_zodiac sun.longitude).formatted (* 10°22'22" Capricorn *)
```

## Quick start

```ts
import { calculateChart, ephemeris, time, zodiac } from 'celestine';

const birth = {
  year: 2000, month: 1, day: 1, hour: 12, minute: 0, second: 0,
  timezone: 0, latitude: 51.5074, longitude: -0.1278,
};
const jdUT = time.toJulianDate(birth);
const sun = ephemeris.getSunPosition(time.toTT(jdUT));
console.log(jdUT); // 2451545
console.log(zodiac.eclipticToZodiac(sun.longitude).formatted); // 10°22'22" Capricorn
const chart = calculateChart(birth, { houseSystem: 'placidus' });
console.log(chart.planets.find((planet) => planet.name === 'Sun')?.signName); // Capricorn
console.log(chart.angles.ascendant.formatted);
```

There is one entry, `celestine`. Every module is a namespace of it (`time`,
`ephemeris`, `zodiac`, `houses`, `aspects`, `chart`, `events`, `transits`,
`progressions`), and every function, constant and type is also exported by name. The
package is an ES module graph without side effects plus one CommonJS bundle, so
bundlers keep only the modules behind the names you import.

## Accuracy

Geocentric apparent positions (light time and aberration applied) against the
[JPL Horizons fixtures](ocaml/test/fixtures/horizons) that 0.9.0 was tested on, mean
ecliptic and equinox of date, input times TT. The fixtures' IAU 1976 precession frame is
converted to the library's frame before comparing. Values are maximum absolute errors
over all fixture rows in arcseconds (measured 2026-12-16), not bounds between samples.

| Body | Fixture dates (TT) | Rows | 0.10.0 longitude / latitude (″) | 0.9.0 limit longitude / latitude (″) |
|---|---|---:|---:|---:|
| Sun | 1800–2200 | 123 | 0.118 / 0.024 | 0.33 / 0.16 |
| Moon | 1900–2100 | 123 | 2.954 / 0.935 | 8 / 1.4 |
| Mercury | 1800–2200 | 176 | 0.191 / 0.072 | 1.21 / 0.76 |
| Venus | 1800–2200 | 148 | 0.286 / 0.095 | 0.61 / 0.47 |
| Mars | 1800–2200 | 148 | 0.492 / 0.070 | 1.24 / 0.72 |
| Jupiter | 1800–2200 | 123 | 0.896 / 0.076 | 1.43 / 0.67 |
| Saturn | 1800–2200 | 123 | 0.446 / 0.174 | 1.8 / 1.1 |
| Uranus | 1800–2200 | 123 | 1.389 / 0.202 | 3.6 / 0.7 |
| Neptune | 1800–2200 | 123 | 1.844 / 0.058 | 4.9 / 0.38 |
| Pluto | 1885–2099 | 91 | 1.185 / 0.344 | 3.4 / 0.37 |
| Chiron | 1950–2050 | 123 | 0.209 / 0.157 | 21000 / 2400 |

The 0.9.0 column is the limit 0.9.0's CI enforced for its default (non-`precise`)
getters. The engine tests (`npm run test:engine`) read every row of these fixtures and
fail if a body exceeds 1.25 × its measured maximum.

- **Small bodies.** Chiron, Ceres, Pallas, Juno and Vesta are part of the same
  integrated model. Against 1,067 Horizons directions over 1800–2200 the maximum errors
  are 0.67″, 0.37″, 0.58″, 0.49″ and 0.54″ (0.9.0's opt-in `celestine/precise` models:
  0.70″, 0.83″, 0.77″, 0.81″, 0.76″; its default getters were degrees off).
- **Supported dates.** Sun, Moon, planets and Pluto cover 1000–3000 CE; the five small
  bodies cover 1800–2200 CE. Outside its span a position is `NaN` in every field and
  searches throw. `ephemeris.getSupportedRange(body)` returns the span.
- **True equinox.** With `includeNutation: true` positions are referred to the true
  equinox of date. Nutation (rigid Earth from the model's own torques, then the published
  non-rigid Earth transfer function of Mathews, Herring & Buffett 2002) is within 0.0094″ of
  IAU 2000A in Δψ over 1800–2200, and within 0.007″ of IAU 2000B in Δε.
- **Events.** Event searches are complete on their window: the sampling step follows
  from a proven bound on how fast the searched quantity can change, so no crossing
  between samples is missed. Each event is refined to 10⁻⁶ day. Measured against
  external references ([events.md](ocaml/docs/events.md)): greatest eclipse 2019–2030
  within 13.3 s of NASA's canon (56 eclipses), lunar phases 1900–2025 within 46.4 s of
  USNO's minute-rounded times, rise, set and culmination within 0.43 s of Horizons.

More references (ERFA for houses and sidereal time, USNO for ΔT) are listed per module
in [`ocaml/docs/`](ocaml/docs). The [accuracy page](https://anonyfox.github.io/celestine/accuracy/)
is regenerated on every docs deploy.

## Size and speed

Gzipped size (fflate level 9) of an esbuild bundle (minified, neutral platform) that
imports only the named functions through the root, against 0.9.0. 0.9.0 is measured
with its `celestine/precise` small bodies wherever the import needs positions and with
`celestine/events` in "everything", because 0.10.0 includes both.

| Import | 0.10.0 | 0.9.0 |
|---|---:|---:|
| everything | 116.8 KB | 94.8 KB |
| `toJulianDate` | 0.3 KB | 0.4 KB |
| `eclipticToZodiac` | 0.6 KB | 0.7 KB |
| `getSunPosition` | 9.1 KB | 2.8 KB |
| `getMercuryPosition` | 10.6 KB | 4.2 KB |
| `findSeasons` | 13.7 KB | 4.4 KB |
| `getAllPositions` | 67.6 KB | 48.7 KB |
| `searchTransits` | 75.6 KB | 51.4 KB |
| `calculateProgression` | 80.7 KB | 53.5 KB |
| `calculateChart` | 84.8 KB | 60.7 KB |
| `events` namespace | 87.6 KB | 60.1 KB |

A single-body getter carries that body's series and Earth's; anything that needs
several bodies carries the whole model.

Speed, measured cold per call with varying inputs (no caches across calls) in Node,
as a fraction of 0.9.0's time ([`ocaml/docs/`](ocaml/docs)):

| Workload | 0.10.0 time / 0.9.0 time |
|---|---:|
| single positions and `getAllPositions` | 0.37–0.90 |
| `calculateChart` | 0.40 |
| `findAllAspects` (10 bodies with speeds) | 0.24 |
| `getTransits` | 0.40 |
| `searchTransits` | 0.11 |
| `calculateProgression` | 0.48 |
| longitude event searches (ingresses, stations, phases, aspects) | 0.05–0.37 |
| eclipses and local circumstances | 0.29–0.56 |

## API overview

All Julian Dates passed to positions and searches are TT; angles are degrees and
distances AU. Full signatures are in the [API documentation](https://anonyfox.github.io/celestine).

| Namespace | Main functions |
|---|---|
| `time` | `toJulianDate`, `fromJulianDate`, `toTT`, `toUT`, `deltaTAt`, `greenwichMeanSiderealTime`, `greenwichApparentSiderealTime`, `localSiderealTime`, `earthRotationAngle`, `meanObliquity`, `trueObliquity`, `nutation` |
| `ephemeris` | `getSunPosition` … `getVestaPosition`, `getPosition`, `getAllPositions`, `isRetrograde`, `getMeanNode`, `getTrueNode`, `getMeanLilith`, `getTrueLilith`, `observe`, `getPhase`, `getAngularSeparation`, `getDiskRadius`, `getHeliocentricPosition`, `getOrbitalElements`, `getLunarArguments`, `keplerAnomalies`, `getSupportedRange` |
| `zodiac` | `eclipticToZodiac`, `formatZodiacPosition`, `getSignInfo`, `getPlanetaryDignity`, `isRuler`, `isExalted`, `isDetriment`, `isFall` |
| `houses` | `calculateAngles`, `calculateAscendant`, `calculateMidheaven`, `placidusHouses`, `kochHouses`, `equalHouses`, `wholeSignHouses`, `porphyryHouses`, `regiomontanusHouses`, `campanusHouses` |
| `aspects` | `findAllAspects`, `calculateAspects`, `detectAspect`, `findPatterns`, `detectGrandTrine`, `detectTSquare`, `detectGrandCross`, `detectYod`, `detectKite`, `detectMysticRectangle`, `detectStellium` |
| `chart` | `calculateChart` (civil time and place), `calculateChartAt` (TT Julian Date and place) |
| `events` | `findSignIngresses`, `findStations`, `findLunarPhases`, `getMoonPhase`, `findSeasons`, `findAspectTimes`, `findVoidOfCourseMoon`, `findRiseSet`, `findCulminations`, `findEclipses`, `findNextEclipse`, `findPreviousEclipse`, `getSolarEclipseLocal`, `getLunarEclipseLocal`, `findAscendantSigns`, `getSignsDuring`, `findTransitPasses`, `localDayBounds` |
| `transits` | `getTransits`, `searchTransits`, `findNextTransit`, `findHouseIngresses`, `findRetrogradePeriods`, `getRetrogradeProgress`, `chartToNatalPoints`, `transitOrb` |
| `progressions` | `calculateProgression`, `findProgressionEvents`, `progressedJD`, `progressionRate` |

Transits and progressions take a natal chart from `calculateChart`:

```ts
import { calculateChart, calculateProgression, searchTransits, time } from 'celestine';

const natal = calculateChart({
  year: 1990, month: 4, day: 26, hour: 11, minute: 50,
  timezone: 'Europe/Berlin', latitude: 52.52, longitude: 13.405,
});
const start = time.toTT(time.toJulianDate({ year: 2026, month: 1, day: 1, hour: 0, minute: 0, second: 0 }));
for (const pass of searchTransits(natal, start, start + 365, { bodies: ['Saturn'] })) {
  console.log(pass.aspect, pass.point, pass.exact.map((hit) => hit.jdUT));
}
const progressed = calculateProgression(natal, start);
console.log(progressed.planets.find((body) => body.name === 'Moon')?.formatted);
```

Eclipses and their local circumstances:

```ts
import { findNextEclipse, getSolarEclipseLocal } from 'celestine';

const eclipse = findNextEclipse(2461150.5, { kinds: ['solar'] }); // TT, April 2026
if (eclipse.kind === 'solar') {
  const reykjavik = { latitude: 64.1466, longitude: -21.9426 };
  const local = getSolarEclipseLocal(eclipse, reykjavik);
  console.log(eclipse.type, local.localType, local.maximum.jdUT, local.duration);
}
```

## Time scales and frames

`time.toJulianDate` returns **UT**. Ephemeris getters and event searches take **TT**:
convert with `time.toTT(jdUT)` and back with `time.toUT(jdTT)`. Every event carries
both, `jd` (TT) and `jdUT`. `calculateChart` takes civil time (a UTC offset in hours or
an IANA zone name) and applies ΔT itself; its `deltaT` option overrides the model's
value in seconds.

The default frame is the **mean ecliptic and equinox of date**. `includeNutation: true`
selects the true equinox of date everywhere it is accepted (positions, charts, event
searches); a chart then also uses apparent sidereal time and the true obliquity.
Swiss Ephemeris, astro.com and almanacs use the true equinox, so pass
`includeNutation: true` when comparing with them. ΔT comes from tidal physics plus the
measured record (Stephenson, Morrison and Hohenkerk 2016; USNO); future values are
extrapolated and uncertain. More in the [guide's pitfalls](docs/GUIDE.md#pitfalls).

## Documentation

- [Module guide](docs/GUIDE.md): usage per namespace and the pitfalls.
- [Comparison](docs/COMPARISON.md) with other ephemeris libraries.
- [API documentation](https://anonyfox.github.io/celestine).
- [CHANGELOG](CHANGELOG.md), including the migration list from 0.9.0.
- Runnable integrations: [Node CLI](examples/node-cli.mjs),
  [browser natal chart](examples/browser-natal-chart.html) and
  [Cloudflare Worker](examples/cloudflare-worker.ts).

## Contributing and security

See [CONTRIBUTING.md](CONTRIBUTING.md) for setup and checks,
[SECURITY.md](SECURITY.md) for private vulnerability reporting, and
[AGENTS.md](AGENTS.md) for the regression contract.

[MIT license](LICENSE) · [Sponsor development](https://github.com/sponsors/Anonyfox)
