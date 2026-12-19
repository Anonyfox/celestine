# Chart reference data

Test-only; never shipped.

`horizons-charts.json`: `node scripts/fixtures/fetch-chart-reference.mjs` (retrieved 2026-12-14).

- **Charts:** 40 seeded birth moments in UT (30 in 1900–2024, 10 in 1800–1899), at seeded places between ±65° latitude.
- **Bodies:** apparent ecliptic longitude and latitude of Sun … Pluto from the JPL Horizons API (observer tables, quantity 31, geocentric `500@399`, IAU 1976/1980 true ecliptic and equinox of date, body centres).
- **Sidereal time:** the local apparent sidereal time at each place (quantity 7, geodetic site).
- **Time scale:** Horizons reads UT as UT1 before 1962 and as UTC after.
