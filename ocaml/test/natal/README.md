# Natal reference data

`swiss.json` is the four-chart Swiss Moshier mean-of-date reference described
in [Natal](../../NATAL.md). Regenerate it with the adjacent `reference.py`.

`pluto-horizons.json` is a separate Pluto body-centre reference, fetched
December 10, 2026. From the repository root run

```sh
node scripts/horizons/fetch-fixtures.mjs --rewrite-pluto-history
```

The opt-in mode samples 86 distinct annual epochs in 1800–1885 plus the exact
Ulm natal TT. It queries Horizons target 999 from Earth centre 500@399 with
ICRF light-time and stellar-aberration corrected vectors in AU. It rotates to
the mean ecliptic/equinox of date, checks the corresponding true-frame
longitude against observer quantity 31, and estimates longitude speed from
vectors ±0.025 day about each epoch. Observer queries use TT; for vector
queries the generator converts to TDB using the leading periodic terms. The
fixture records the source solution identifiers returned by JPL.

Training is separate. `uv run --with numpy==2.5.5 --with jplephem==2.24 ocaml/gen/pluto/fit.py`
generates the OCaml coefficients from geometric DE440 Sun-centred, J2000
ecliptic states of target 9 at different epochs. Neither Swiss nor these
validation rows enter the fit.

## London Moon

Regenerate `moon-horizons.json` with
`node scripts/horizons/fetch-fixtures.mjs --rewrite-london-moon`.
The generator queries DE441 for the Moon's centre (301) relative to Earth's
centre (500@399) at the birth TT and at 15 daily offsets on either side.
It requests both geometric and light-time plus stellar-aberration corrected
ICRF vectors at TDB, rotates each vector to the mean ecliptic of date at TT,
and checks the apparent longitude against the separate quantity 31 observer
table. London sets the instant only. There is no topocentric parallax in a
natal planetary longitude. The data are independent of the model coefficients.
