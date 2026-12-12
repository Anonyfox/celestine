# Geocentric catalog cross-check

Regenerate from the repository root with
`node scripts/horizons/fetch-fixtures.mjs --rewrite-accuracy`. The inputs are
16 irregular TT epochs per body over 1801–2199 (Moon 1901–2099, Pluto
1801–2099), plus the 14 NASA greatest-eclipse epochs for the Sun and Moon.
Sampling is fixed independently of the model. The JSON names each Horizons
target, origin and returned solution. Each row uses light-time and
aberration-corrected ICRF vectors rotated to the mean ecliptic of date.
Vector queries convert TT to TDB. An observer quantity 31 query checks the
frame at the central TT. Longitude speed comes from vectors ±0.005 day apart.
Range is in AU and follows the apparent vectors except for the Moon, whose
kernel returns geometric range. Its reference uses a separate NONE query.

Run `node ocaml/js/audit-accuracy.mjs` after building the rewrite. The report
gives the largest native-or-JS error in longitude (arcseconds), latitude
(arcseconds), range (km) and longitude speed (arcseconds/day), followed by
the TT date of each maximum. Limits in the catalog suite are regression
ceilings for these particular rows. They do not predict errors between rows.

For Pluto the audit includes a further 32 epochs between 2100 and 2199 and
the TT of the 2198 chart. These are geocentric body-centre (999) validation
samples. The future correction uses heliocentric barycentre (9) training
states at 192 different Chebyshev nodes. Regenerate its coefficients with
`uv run --with numpy==2.5.5 --with jplephem==2.24 ocaml/gen/pluto/fit.py`.

The same fixture command produces `lunar-orbit.json`. Its 34 epochs use
geometric DE441 Moon vectors at the centre and at ±0.001 day. All three are
rotated into one fixed central ecliptic before computing angular momentum and
the eccentricity vector. Node and apogee are in the mean ecliptic of date.

Generate `barycentric.json` with
`node scripts/horizons/fetch-fixtures.mjs --rewrite-barycentric`.
The geometry rows give JD TT, geometric heliocentric mean-of-date longitude
and latitude (degrees), and range (AU). The 24 Venus ingress rates use
the original bracket midpoints. Each row gives JD TT, the true-equinox flag,
and apparent geocentric longitude speed in degrees/day. A five-point
derivative with 0.025-day spacing uses LT+S vectors rotated at each epoch
for the mean equinox, and observer quantity 31 for the true equinox.


The [Neptune motion checks](../../gen/neptune/README.md) use 107 independent
Neptune-centre epochs, including daily samples and patch joins, and 12 separate
system-barycentre observations at both exterior transitions. Regenerate
`neptune-motion.json` with
`node scripts/horizons/fetch-fixtures.mjs --rewrite-neptune-motion`.

## Jupiter and Saturn

The OCaml rewrite additionally checks Jupiter and Saturn against Horizons quantity 45 (airless apparent ICRF RA/Dec, including gravitational light deflection). The generator rotates these observations to mean ecliptic of date at the same 123 TT epochs per body. The Q2 and Q31 observations in the same file support independent body-centre and barycentre timing comparisons. Regenerate only this supplementary fixture with `node scripts/horizons/fetch-fixtures.mjs --rewrite-giant-centres`. The output is `ocaml/test/accuracy/giant-centres.json`.
