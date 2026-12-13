# Events: stations, ingresses, phases, seasons, aspect times, void of course

Spec: [formal/Spec/Events.lean](../../formal/Spec/Events.lean) on the search kernels of
[formal/Spec/Search.lean](../../formal/Spec/Search.lean). Engine: [events.ml](../lib/events.ml).
JS: `celestine/events` (`findStations`, `findSignIngresses`, `findLunarPhases`, `getMoonPhase`,
`findSeasons`, `findAspectTimes`, `findVoidOfCourseMoon`).

Module 11 phase A. Rise/set/transit/twilight (B), eclipses (C), transit passes, ascendant signs
and local-day helpers (D) follow.

## Model

Every event is a crossing, or a sign change of the rate, of an apparent geocentric ecliptic
longitude of date λ(t) (module 5–7 positions, mean equinox of date or true with
`includeNutation`), or of a difference of two:

| Event | Function | Targets |
|---|---|---|
| Ingress | λ | 0, 30, …, 330 |
| Season | λ☉, true equinox (the USNO definition) | 0, 90, 180, 270 |
| Lunar phase | λ☾ − λ☉ | 0, 90, 180, 270 (or a subset) |
| Aspect | λ_a − λ_b, or λ_a − a fixed longitude | φ and 360 − φ per aspect φ |
| Station | λ′ changes sign | — |
| Void of course | from the Moon's last exact Ptolemaic aspect in a sign to its next ingress | — |

**Completeness.** `Spec.Search.crossings` samples λ with its analytic rate λ′ and steps by the
safe step of a curvature bound M ≥ |λ″| and the rate error: no crossing between two samples can be
missed (`Spec.Search.safe_step`). The bound comes from the geometry:
`longitude_accel_bound` proves |λ″| ≤ |a|/ρ + v²/ρ² for the projected geocentric vector, and
`difference_bound` adds the bounds of two longitudes. The engine takes per-body M at 1.5× the
maximum of |λ″| measured on this model over 1000–3000 (Sun 0.001, Moon 0.8, Mercury 0.3 °/day²,
…); the test re-measures it. Stations use `Spec.Search.extrema` with a step under 0.8× the
smallest gap between stations measured on the model (Mercury 15.8 days, …). The analytic speed
agrees with the longitude's derivative within 2.3e-6 °/day (module 5 exam); the rate error
allowance is 1e-5. Every event is refined to 1e-6 day.

The Sun, the Moon and the mean points never station. The true node's and true Lilith's speeds
flicker through zero within hours, so their stations are not defined: `findStations` refuses
them.

**Time.** Inputs and events in TT. `jdUT` is UT1 = TT − ΔT (module 2).

## Exam (ocaml/test/events)

USNO: lunar phases and seasons 1900–2100 one-to-one in UT. In the observed-ΔT era (≤ 2025) the
comparison is of the event geometry. After 2025, USNO's UT carries its own ΔT extrapolation
(≈ 115 s by 2100; module 2 predicts more): a prediction choice, reported but not counted.

| Event | events | max | RMS | main max |
|---|---:|---:|---:|---:|
| USNO phases 1900–2025 (UT, minute-rounded ±30 s) | 6234 | 46.4 s | 18.1 s | 50.0 s |
| USNO seasons 1900–2025 | 504 | 38.1 s | 18.3 s | 39.6 s |

JPL Horizons (TT; main's fixtures). The fixtures' frame of date is IAU 1976 precession with the
IAU 1980 obliquity, about 0.3″/century from ours (module 5). Frame-dependent events are
also shown with that convention removed ("frame-corrected"). Ingresses are shown as the implied
longitude error (time error × speed).

| Event | max | main max |
|---|---:|---:|
| Lunar phases (64) | 5.7 s | 14.5 s |
| Seasons, true equinox, frame-corrected (44) | 4.9 s | 7.5 s |
| Seasons, mean equinox, frame-corrected (44) | 4.1 s | 7.7 s |
| Ingresses, frame-corrected (12 per body) | Sun 0.14–0.26″, Moon 2.6″, Mercury … Pluto 0.17–0.94″ | 0.28–6.8″ |
| Aspects: Moon, Sun, Mercury, Mars, Jupiter | 5.3, 8.2, 9.0, 39, 111 s | 8.0, 17.2, 54.1, 65.3, 369 s |
| Aspects to a fixed longitude (Mercury, mean / true) | 11.4 / 9.9 s | 28.8 / 28.2 s |
| Stations: Mercury, Venus, Mars | 0.13, 0.23, 0.59 min | — |
| Stations: Jupiter, Saturn, Uranus, Neptune | 4.9, 7.9, 7.2, 9.0 min | — |
| Stations: Pluto | 75 min | — |

Station references are quartic fits to Horizons longitudes. Slow bodies' stations are flat:
Pluto's longitude moves ≈ 0.01″ in an hour around a station, so 75 min is below 0.1″ of
position error.

## API

TT Julian Dates in, events with `jd` (TT) and `jdUT` out. One option, `includeNutation`. Windows
outside a body's modelled span throw `RangeError` (positions are NaN there).

- `findStations(body, startJD, endJD, opts)` → `{ jd, jdUT, body, type: 'retrograde'|'direct',
  longitude, sign, signName }`.
- `findSignIngresses(body, startJD, endJD, opts)` → `{ …, sign, signName, previousSign,
  previousSignName, retrograde }`.
- `findLunarPhases(startJD, endJD, { phases?, includeNutation? })` → `{ jd, jdUT, phase,
  moonLongitude, sunLongitude }`.
- `getMoonPhase(jd, observer?)` → `{ elongation, phaseAngle, illumination, waxing, phase,
  phaseName }`. `elongation` is λ☾ − λ☉ in [0, 360) (Δψ cancels). Phase angle and illumination
  come from 3-D geometry, topocentric with an observer.
- `findSeasons(startJD, endJD)` → `{ jd, jdUT, type }`.
- `findAspectTimes(body, target, startJD, endJD, { angles?, includeNutation? })` → `{ jd, jdUT,
  body, target, angle, increasing }`. `target` is a body or a fixed longitude. `increasing` means
  the unsigned separation grows afterwards (always true at 0°, false at 180°).
- `findVoidOfCourseMoon(startJD, endJD, { bodies?, includeNutation? })` → complete void periods
  overlapping the window: `{ start, startUT, end, endUT, sign, signName, nextSign, nextSignName,
  lastAspect: { body, angle, jd, jdUT } | null }`.

## Cost

- **Speed.** Each search is a whole window from scratch. The gate measures 64 windows per
  workload; see the bench table in the gate output. They are 1.7–12× faster than main: the
  certified step lets fast bodies take long strides, and one position evaluation returns the
  rate with the value.
- **Size.** `celestine/events` bundles the ephemeris it searches (one self-contained bundle per
  subpath).
