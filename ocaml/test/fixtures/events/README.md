# Event reference data (copied verbatim from main)

Copied unchanged from `src/events/__fixtures__/` on main (retrieved 2026-10-24; full provenance,
request parameters and frame conventions in that directory's README.md):

- `usno-phases.json`, `usno-seasons.json`: USNO API lunar phases and equinoxes/solstices
  1900–2100, `[jdUT, index]`, UT minute-rounded (±30 s).
- `horizons-events.json`: phases, seasons, sign ingresses and aspects from JPL Horizons apparent
  ecliptic longitudes (quantity 31, true equinox of date, TT); `jd` true frame, `jdMean` mean frame.
- `horizons-stations.json`: stations from quartic fits to Horizons longitudes (true `jd`, mean `jdMean`).
- `consumer-stations-2026-2027.json`: an independent consumer reference, UT to the minute.
- `illumination.json`: the Moon's illuminated fraction from Horizons.

Test-only; never shipped.
