# Event reference data

Test-only; never shipped.

## Copied verbatim from main

From `src/events/__fixtures__/` on main; full provenance, request parameters and frame conventions
are in `MAIN-README.md` here (main's README, copied verbatim):

- `usno-phases.json`, `usno-seasons.json`: USNO API lunar phases and equinoxes/solstices
  1900–2100, `[jdUT, index]`, UT minute-rounded (±30 s).
- `horizons-events.json`: phases, seasons, sign ingresses and aspects from JPL Horizons apparent
  ecliptic longitudes (quantity 31, true equinox of date, TT); `jd` true frame, `jdMean` mean frame.
- `horizons-stations.json`: stations from quartic fits to Horizons longitudes (true `jd`, mean `jdMean`).
- `consumer-stations-2026-2027.json`: an independent consumer reference, UT to the minute.
- `illumination.json`: the Moon's illuminated fraction from Horizons.
- `nasa-eclipses.json`, `nasa-eclipses-2026-2028.json`: NASA's solar and lunar eclipse catalogues
  (Five Millennium Canons, 2019–2030 and 2026–2028) with TD of greatest eclipse, type, gamma,
  magnitudes and lunar phase durations.
- `nasa-solar-local-2026.json`: NASA's city table for 2026-08-12 (minute-rounded contacts).
- `ascendant-signs.json`: ascendant sign boundaries from ERFA `gmst82`/`obl80` (main's
  derivation, five day-long cases).
- `horizons-transit-passes.json`: Horizons apparent longitudes (quantity 31) at main's transit
  pass boundaries and exact hits.
- `local-day/iana.json`: local-day bounds for IANA zones (DST, half-hour shifts, skipped dates).
- `horizons-chiron-events.json`, `chiron-observer-holdout.json`: Chiron ingresses, stations and
  spot longitudes, and a 189-row observer holdout (Horizons quantity 31, TT).
- `horizons-eclipses.json`: Horizons Sun and Moon longitudes at the NASA TT epochs of
  `nasa-eclipses.json`.
- `horizons-phase-longitudes.json`: Horizons Moon and Sun longitudes at main's 148 phase instants
  of 2025–2027.
- `frame.json`: three Sun epochs confirming that quantity 31 is the true equinox of date.

These five files are checked through the public JS API in `ocaml/js/test/reference.test.mjs`.

## Fetched for the rewrite (module 11 phases B and C, retrieved 2026-12-14)

- `usno-rstt.json`, `horizons-horizon.json`: `scripts/fixtures/fetch-horizon-events.mjs`.
  Five public sites (Greenwich, the equator at 78.5° W, 33.87° S 151.21° E, 64.15° N 21.94° W,
  69.65° N 18.96° E), 12 seeded dates each, 1950–2024. USNO one-day tables (UT, minute) for
  the Sun and the Moon. Horizons observer tables (airless elevation, angular diameter, local
  apparent hour angle; 2-minute TT steps) for the Sun, the Moon, Mars and Jupiter. From these:
  - rise and set where the elevation crosses −(34′ + diameter/2);
  - upper and lower culminations where the hour angle crosses 0 h and 12 h;
  - civil twilight where the Sun crosses −6°.

  Each crossing is the root of the cubic through the four samples around it.
- `horizons-eclipse-geometry.json`, `horizons-eclipse-local.json`:
  `scripts/fixtures/fetch-eclipse-reference.mjs`. The NASA Canon's definitions (k = 0.2725076 /
  0.272281, R☉ = 696 000 km, 1% umbral enlargement) applied to Horizons' geocentric apparent Sun
  and Moon (2-minute TT steps, ±4.5 h) for every eclipse of `nasa-eclipses.json`. Each entry
  gives:
  - greatest eclipse (minimum of ρ²);
  - gamma;
  - lunar magnitudes;
  - lunar contacts (P1, U1, U2, U3, U4, P4).

  Local: topocentric Sun and Moon at 30-second steps for the cities of
  `nasa-solar-local-2026.json`. From these:
  - contacts, where the separation crosses the radii;
  - maximum, from the minimum of the squared separation;
  - magnitude and obscuration.

## Main's maxima against the rewrite's references

Main's maxima against the Horizons-based eclipse references were measured once with
`dist/events` (2026-12-14):

| Quantity | Main |
|---|---:|
| Greatest eclipse | 17.25 s |
| Gamma | 4.37e-4 |
| Umbral magnitude | 8.05e-4 |
| Penumbral magnitude | 7.98e-4 |
| Lunar contacts | 40.18 s |
| Local maximum | 17.03 s |
| Local magnitude | 7.25e-4 |
| Local obscuration | 6.19e-4 |
| Local contacts | 17.98 s |

Against NASA's catalogue (main's own test): 17.10 s, gamma 4.23e-4, solar / umbral / penumbral
magnitude 5.33e-4 / 7.01e-4 / 7.00e-4. Transit passes (main's test): Moon 2.77″, Mars 0.20″,
Jupiter 0.29″, Saturn 0.23″.
