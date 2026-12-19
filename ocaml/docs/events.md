# Events: when things happen

Spec: [formal/Spec/Events.lean](../../formal/Spec/Events.lean) and
[formal/Spec/Eclipses.lean](../../formal/Spec/Eclipses.lean) on the search kernels of
[formal/Spec/Search.lean](../../formal/Spec/Search.lean). Engine: [events.ml](../lib/events.ml),
[eclipses.ml](../lib/eclipses.ml). JS: the `events` namespace.

| Phase | Functions |
|---|---|
| A | `findStations`, `findSignIngresses`, `findLunarPhases`, `getMoonPhase`, `findSeasons`, `findAspectTimes`, `findVoidOfCourseMoon` |
| B | `findRiseSet` (rise, set, twilights, any altitude), `findCulminations` |
| C | `findEclipses`, `findNextEclipse`, `findPreviousEclipse`, `getSolarEclipseLocal`, `getLunarEclipseLocal` |
| D | `findAscendantSigns`, `getSignsDuring`, `findTransitPasses`, `localDayBounds` |

Main's `searchTransitPasses` and `chartToNatalPoints` read natal charts and the transit orb
configuration; they move to module 12 (chart and transits), on top of `findTransitPasses`.

**Time.** Inputs and events in TT. `jdUT` is UT1 = TT − ΔT (module 2). Every search is complete
on its window (no event between samples is missed) and refines each event to 1e-8 day (about 1 ms).

## A. Longitude events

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

**Completeness.** `crossings` (`Spec.Search.safe_step`, `certify`) samples λ with its analytic rate λ′ and steps by the
safe step of a curvature bound M ≥ |λ″| and the rate error: no crossing between two samples can be
missed (`Spec.Search.safe_step`). The bound comes from the geometry:
`longitude_accel_bound` proves |λ″| ≤ |a|/ρ + v²/ρ² for the projected geocentric vector, and
`difference_bound` adds the bounds of two longitudes. The engine takes per-body M at 1.5× the
maximum of |λ″| measured on this model over 1000–3000 (Sun 0.001, Moon 0.8, Mercury 0.3 °/day²,
…). In the true equinox the nutation adds at most Σ |Aᵢ| ωᵢ² = 2.27e-5 °/day² over module 4's
series (`series_accel_bound`; it cancels in differences). The test re-measures every bound.
Stations use `extrema` (`Spec.Search.station_kind`, `sign_change`) with a step under 0.8× the smallest gap between stations
measured on the model (Mercury 15.8 days, …). The analytic speed agrees with the longitude's
derivative within 2.3e-6 °/day (module 5 exam); the rate error allowance is 1e-5.

The Sun, the Moon and the mean points never station. The true node's and true Lilith's speeds
flicker through zero within hours, so their stations are not defined: `findStations` refuses
them.

## B. Rise, set, culmination, twilight

A horizon event is a crossing of s = sin(altitude) = u·d̂ with sin h₀: u the geodetic zenith,
d the topocentric apparent direction (parallax and diurnal aberration as in the observation
layer). sin(altitude) rather than the altitude keeps s smooth through the zenith. Its rate is
analytic: the body's apparent geocentric velocity of date minus the observer's (ω × o), the
zenith rotating at ω, and for the standard horizon the limb's rate. The rotation bounds the
curvature: s = a + b cos H gives |s″| ≤ θ̇² ≈ 39.7/day² (`altitude_rotation_deriv`,
`rotation_accel_bound`); every body measures ≤ 39.7 at |φ| ≤ 80°, and the bound is 50.
Culminations are crossings of the topocentric hour angle with 0° and 180° (|H″| ≤ 53 °/day²
for the Moon's diurnal parallax, 0.75 for the rest).

| Horizon | h₀ (geometric altitude of the centre) |
|---|---|
| `'standard'` | −(34′ + semidiameter): the upper limb with standard refraction (points: −34′) |
| `'civil'`, `'nautical'`, `'astronomical'` | −6°, −12°, −18° (dawn is a rise, dusk a set) |
| a number | that altitude |

## C. Eclipses

Global: the definitions of NASA's Five Millennium Canons on geocentric apparent states in the true
equator of date, in Earth radii. The shadow axis runs along s − m through the Moon (solar) or
along s through the Earth (lunar). ρ is the distance of the Earth's centre (solar) or of the
Moon (lunar) from it. Greatest eclipse is the minimum of ρ² = |m|² − (m·u)²
(`axis_distance_sq`), found as the root of its analytic rate (`axis_distance_rate`), not by
golden-section search. Then the Canon's quantities:
- **solar:** oblate Earth, the penumbral and umbral cones L₁, L₂, central or not, the hybrid test
  at the ends of the central path;
- **lunar:** the shadow radii 1.01 π☾ ∓ s☉ + π☉, magnitudes.

The Canon's constants are inputs: k = 0.2725076 for the penumbra and 0.272281 for the umbra,
R☉ = 696 000 km, and the 1% umbral enlargement.

Local:
- **Solar.** Topocentric Sun and Moon with exact rates. A pass's maximum is the deepest
  minimum of |â × b̂|², which is smooth even on a central pass where the separation has a corner.
  The contacts are where the separation equals s☉ + r☾ (partial) or |s☉ − r☾ᵤ| (central), one on
  each side of the maximum, where the separation is monotone.
- **Lunar.** The contacts are global (P1, U1, U2, U3, U4, P4): the magnitudes cross 0 and 1,
  unimodal about greatest eclipse.
- **Root-finding.** Every root is refined by Newton steps on the exact rate, kept inside its
  monotone bracket.
- **Visibility.** The body's centre is above the horizon at an end of the phase, or across a
  rise or set inside it. This is exact; no sampling is involved.

## D. Ascendant signs, transit passes, local days

- **Ascendant.** With θ the local sidereal time, dλ_asc/dθ ∝ cos ε + tan φ sin ε sin θ > 0
  below the polar circles (`ascendant_monotone`). So each sign cusp rises once per sidereal
  day, at θ = α − acos(−tan φ tan δ). Each boundary is the crossing of that nearly linear
  function (no ephemeris). There are two frames: mean (GMST at UT1, ε_A), or true (GAST,
  ε_A + Δε, the true equinox).
- **Transit passes.** Orb boundaries are crossings of λ − L at a ± orb and 360 − a ± orb, and
  exact hits at a and 360 − a, all from the certified kernel. Membership in the orb is constant
  between consecutive crossings and is read once per segment.
- **Local days.** `localDayBounds({ year, month, day }, timeZone)` returns the half-open day in
  TT (for the searches) and in UT, with its length and the UTC offsets at both ends. If one UTC
  offset holds over midnight ± 14 h, midnight is the instant midnight − offset (3 Intl calls).
  Otherwise each offset transition is found to the second.

## Exam (ocaml/test/events)

| Event | reference | max | main max |
|---|---|---:|---:|
| Lunar phases 1900–2025 (6234) | USNO UT, minute-rounded | 46.4 s | 50.0 s |
| Seasons 1900–2025 (504) | USNO UT | 38.1 s | 39.6 s |
| Lunar phases (64) | Horizons TT | 5.7 s | 14.5 s |
| Seasons, true / mean, frame-corrected (44) | Horizons TT | 4.9 / 4.1 s | 7.5 / 7.7 s |
| Ingresses, frame-corrected (12 per body) | Horizons TT | 0.14–2.6″ | 0.28–6.8″ |
| Aspects: Moon, Sun, Mercury, Mars, Jupiter | Horizons TT | 5.3, 8.2, 9.0, 39, 111 s | 8.0, 17.2, 54.1, 65.3, 369 s |
| Aspects to a fixed longitude (Mercury, mean / true) | Horizons TT | 11.4 / 9.9 s | 28.8 / 28.2 s |
| Stations: Mercury, Venus, Mars | Horizons quartic fits | 0.13, 0.23, 0.59 min | — |
| Stations: Jupiter … Neptune; Pluto | Horizons quartic fits | 4.9–9.0 min; 75 min | — |
| Rise/set (Sun, Moon, Mars, Jupiter; 461) | Horizons TT, 5 sites, 1950–2025 | 0.43 s | — |
| Culminations (473) | Horizons TT | 0.38 s | — |
| Civil twilight (108) | Horizons TT | 0.33 s | — |
| Sun and Moon rise, set, transit, civil twilight (454) | USNO UT, minute-rounded | 30.6 s | — |
| Greatest eclipse, 2019–2030 (56) | NASA Canon | 13.3 s | 17.1 s |
| Gamma | NASA Canon | 2.6e-4 | 4.2e-4 |
| Magnitudes: solar, umbral, penumbral | NASA Canon | 3.9, 4.0, 5.1e-4 | 5.3, 7.0, 7.0e-4 |
| Greatest eclipse | Canon on Horizons | 3.5 s | 17.2 s |
| Gamma; umbral, penumbral magnitude | Canon on Horizons | 2.7e-4; 3.8, 3.8e-4 | 4.4e-4; 8.1, 8.0e-4 |
| Lunar contacts (110) | Canon on Horizons | 5.7 s | 40.2 s |
| Local maximum, contacts (2026-08-12, 10 cities) | Canon on Horizons | 0.48 s, 0.60 s | 17.0 s, 18.0 s |
| Local magnitude, obscuration | Canon on Horizons | 2.5e-5, 2.1e-5 | 7.3e-4, 6.2e-4 |
| Ascendant sign boundaries (60) | ERFA gmst82/obl80 | 0.037 s | 8e-5 s |
| Transit passes: Moon, Mars (frame-corrected) | Horizons at main's times | 0.84″, 0.11″ | 2.77″, 0.20″ |
| Transit passes: Jupiter, Saturn | Horizons at main's times | 0.33″, 0.38″ | 0.29″, 0.23″ |

Notes on the references:
- **USNO.** Times are minute-rounded and in UT. After 2025, USNO's UT carries its own ΔT
  extrapolation (≈ 115 s by 2100). That difference is reported but not counted.
- **Horizons frame.** The fixtures use IAU 1976 precession with the IAU 1980 obliquity, about
  0.3″/century from ours (module 5). Frame-dependent rows are shown with that convention removed.
- **Rise and set.** Horizons' airless elevation, diameter and hour angle at 2-minute TT steps;
  the crossings come from cubic interpolation (`scripts/fixtures/fetch-horizon-events.mjs`).
  Horizons takes its own UT1, so the 0.4 s left is ΔT and convention.
- **"Canon on Horizons".** The Canon's definitions applied to Horizons' Sun and Moon by an
  independent JS implementation (`scripts/fixtures/fetch-eclipse-reference.mjs`). NASA's
  catalogue itself rests on an older ephemeris and rounds to 1 s and 1e-4.
  NASA's 2001–2100 century counts match exactly:
  - solar: 68 total, 72 annular, 7 hybrid, 77 partial;
  - lunar: 85 total, 57 partial, 86 penumbral.
- **Ascendant.** The reference uses IAU 1982 sidereal time, as main does. Ours is derived from
  the model (≈ IAU 2006), about 0.1″ apart (documented behaviour change), hence 0.04 s.
- **Transit passes.** The event times are certified; what remains is the position error at a
  few instants. For Jupiter and Saturn the fixture has 3 and 9 samples in 2024–2026, where
  main's VSOP87 happens to sit about 0.1″ closer. Over module 5's Horizons sample for 2000–2100
  ours is better (Jupiter 0.85″ vs 1.20″, Saturn 0.43″ vs 1.24″); the test checks these rows
  against that accuracy.

## Cost

- **Speed.** The gate measures each search over whole windows from scratch, against main. Every
  workload is faster:
  - longitude searches: 0.05–0.37×;
  - eclipses and local circumstances: 0.29–0.56×;
  - ascendant signs: 0.15×;
  - transit passes: 0.02–0.11×;
  - local days: 0.05×;
  - `getMoonPhase` and `getSignsDuring`: 0.83×.

  Rise and set has no main counterpart: a year of sunrises and sunsets takes 16 ms, a single day
  0.05 ms.
- **Size.** `events` bundles the ephemeris it searches (one self-contained bundle per
  subpath); see the gate's size table.
