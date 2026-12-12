# What the rewrite has been checked against

These are measured errors on named sets of inputs. A largest observed error is
not an upper bound between samples. Agreement between OCaml and Melange tests
the port. It does not supply an independent astronomical reference.

## Moon and eclipses

Horizons geometric and apparent vectors at the 1926 London birth attribute
2.730″ of the original longitude error to the geometric series and 0.664″ to
angular light time. Swiss and Horizons differ by another 0.339″. The retained
correction leaves 0.676″ against Horizons. The 31 surrounding daily epochs
have 0.801″ maximum and 0.398″ RMS apparent longitude error. On the original
123-epoch set the corresponding figures are 1.258″ and 0.584″.

Longitude alone was insufficient for eclipses. At the February 2027 lunar
eclipse the earlier latitude was 1.343″ below Horizons. Expanding the main
latitude and planetary perturbation series and evaluating latitude at emission
reduces that to 0.081″. The geometric range also needed terms whose arguments
were present in the longitude table **with zero range coefficient**. The
generator now selects omitted distance terms independently, down to 10 m in
amplitude. No eclipse epochs enter coefficient selection. The corrected Moon
range is within 0.235 km of independent geometric vectors on the 30 audit
epochs. No solar radius, lunar radius, NASA fixture, or eclipse solver
constant was changed.

| NASA comparison | Before | Current | Existing ceiling |
| --- | ---: | ---: | ---: |
| 2026–2028 maximum absolute gamma error, Earth equatorial radii | 0.000364 | 0.0000941 | 0.000300 |
| 2026–2028 maximum solar magnitude error | 0.0000257 | 0.0000234 | 0.0000250 |

All 56 events in the July 2019–June 2031 fixture match in order, kind and
classification on both targets. Across that wider set, maximum errors are
10.022 seconds at greatest eclipse, 0.0000941 in gamma, 0.000138 in solar
magnitude and 0.000319 in the reported lunar magnitude. The tighter
2026–2028 check remains separate. Local August 2026 solar contact times
differ by up to 55.72 seconds against the existing 90-second limit (the
earlier published measurement was 39.32 seconds). The global solution does
not certify local contacts or visibility at untested sites. The [NASA Besselian elements for February 2026](https://eclipse.gsfc.nasa.gov/SEbeselm/SEbeselm2001/SE2026Feb17Abeselm.html)
illustrate the catalogue's four-decimal gamma and magnitude. The
[NASA reference model](https://eclipse.gsfc.nasa.gov/LEcat5/ephemeris.html)
uses a substantially fuller lunar series. No centre-of-figure offset is
appropriate for this comparison.

The osculating orbit now removes ecliptic frame rotation before constructing
angular momentum and eccentricity. Against 34 geometric DE441 states, maximum
differences are 3.64″ in ascending node and 38.87″ in apogee. An additional
2,001-date Swiss Moshier comparison measures 0.01277° and 0.06715°
respectively. These are different references. The latter also illustrates why
the legacy periodic 'true' lunar points and the osculating orbit should not be
treated as interchangeable.

## Independent catalog and chart measurements

The [fixture instructions](test/accuracy/README.md) identify targets, epochs,
time scales, reference frames and whether range is geometric or apparent.
`node ocaml/js/audit-accuracy.mjs` prints the maximum and its TT epoch for
each coordinate. The runtime suites compare both native OCaml and generated
JS directly against all four reference quantities per row.

The 301 body/epoch pairs give the following maximum absolute errors. The last
column is geocentric longitude speed. The Pluto rows are disjoint.

| Body | Longitude (″) | Latitude (″) | Range (km) | Speed (″/day) |
| --- | ---: | ---: | ---: | ---: |
| Sun | 0.240 | 0.114 | 120.783 | 0.0159 |
| Moon | 1.310 | 0.284 | 0.234 | 0.2696 |
| Mercury | 0.286 | 0.134 | 90.739 | 0.0429 |
| Venus | 0.136 | 0.067 | 22.853 | 0.0133 |
| Mars | 0.361 | 0.049 | 76.715 | 0.0030 |
| Jupiter | 0.365 | 0.188 | 339.147 | 0.0573 |
| Saturn | 0.168 | 0.089 | 602.920 | 0.0184 |
| Uranus | 3.252 | 0.425 | 14,656.663 | 0.0028 |
| Neptune | 0.007 | 0.002 | 121.432 | 0.0007 |
| Pluto | 0.183 | 0.092 | 2,693.566 | 0.0701 |
| Pluto, 2100–2199 | 0.132 | 0.088 | 2,816.103 | 0.0744 |
| Chiron | 0.526 | 0.268 | 13,095.063 | 0.0198 |
| Ceres | 0.439 | 0.412 | 1,219.552 | 0.0201 |
| Pallas | 0.315 | 0.470 | 645.585 | 0.0232 |
| Juno | 0.437 | 0.419 | 535.925 | 0.0169 |
| Vesta | 0.384 | 0.323 | 1,113.861 | 0.0093 |

The 64-chart Swiss Moshier comparison spans 1801–2198, varies birth time,
UTC offset and geographic location, and includes the polar fallback. Run
`uv run --python 3.11 --with pyswisseph==2.10.3.2 -- node ocaml/js/audit-charts.mjs`.
It measures complete default charts on both targets with the same explicit ΔT.
After the Neptune refit the worst longitude, latitude, longitude speed and
cusp differences are 4.615″ (2198 Pluto), 1.747″ (2122 Moon), 1.860″/day
(1983 Jupiter) and 5.468″. The four-chart fixture measures 2.072″, 0.423″,
0.454″/day and 0.426″ respectively. Swiss and Horizons are separate references.
See the [Neptune body-centre fit and frame comparison](gen/neptune/README.md).

The 2198 chart exposed a genuine extrapolation error in the original Pluto
series. At JD 2524143.6208194215 TT, longitude was 1957.296″ low against
Horizons, latitude 617.428″ low. An independent heliocentric residual fit
initially reduced those errors to 0.139″ and 0.051″. Across all 33 future validation
epochs, maximum longitude error falls from 2031.166″ to 2.456″, latitude
from 661.034″ to 0.112″, and speed from 1.092″/day to 0.0744″/day. That first correction left the original series’ 1885–2099 interval unchanged.
The later [DE440 refit](gen/pluto/README.md) also improves the interior. The new correction tapers in during the
first year and tapers out over approximately 2200–2205. The outer taper
serves continuity and is not a precision guarantee. The geocentric
body-centre solution queried here ends in December 2199.

The December 1986 Venus discrepancy fell from +0.667″ to +0.010″.
[The barycentric comparison](BARYCENTRIC.md) gives the geometric diagnosis,
the radius-only experiment, the Mars–Saturn crossing and CPU costs.

## Other checks and limits

| Area | Evidence | What remains outside that evidence |
| --- | --- | --- |
| Time | Civil and Julian boundary tests, USNO observed ΔT samples, explicit UT/TT and offset tests | Future Earth rotation and ΔT are predictions. |
| Zodiac and aspects | Binary64 sign and formatting boundaries, 1,750 fixed-point cases with zero angular or phase mismatches, fixtures for all seven patterns | Conventional definitions and caller-selected orbs have no astronomical reference value. |
| Houses | Seven systems, Swiss cusps, polar tests and an independent 90-digit Placidus equation check | Solver residual and agreement with a rounded Swiss fixture are distinct. See [Houses](HOUSES.md). |
| Physical catalog | JPL body centres, both equinox conventions, speeds, stations and held-out minor-body fits | Sparse time sampling. Kepler fallback outside the fitted minor-body interval can be wrong by degrees. |
| Events and observer geometry | 9,945 USNO lunar phases and 804 seasons (greatest differences 51.40 and 42.48 seconds against minute-rounded UT), plus Horizons ingresses, stations and local sky samples | No all-time completeness proof for event searches, grazing contacts, atmosphere, or terrain. |
| Natal charts and progressions | Independent Swiss charts; chart sharing, symbolic-date calculations and solar-arc identities in integration tests | Progressions are defined transformations. Native/JS agreement alone cannot verify a policy choice. |

For runtime comparisons run `node ocaml/js/bench-natal.mjs` and
`node ocaml/js/bench-ephemeris.mjs --speed-comparison`. The neutral natal JS
bundle is 178,473 minified / 111,930 gzip bytes. The complete ephemeris is
158,574 / 103,261. See [the paired performance and accuracy measurements](BARYCENTRIC-PERFORMANCE.md).

Pre-barycentric Darwin arm64 medians in µs per default chart (64 births, 1950–2013,
12 measured rounds, main c71bcc7e9572):

| Node | Main JS | Rewrite JS | Native OCaml |
| --- | ---: | ---: | ---: |
| 20.20.2 | 170.16 | 92.88 | 51.86 |
| 24.14.1 | 152.14 | 80.78 | 49.39 |

On Node 24 the ten-body call with speed took 64.077 µs on main, 38.832 µs
on the rewrite and 19.966 µs natively. The additional lunar harmonics cost
CPU. The preceding longitude-only measurement was 22.936 µs in generated JS,
13.069 µs natively and 58.104 µs on main. These are separate runs and the
main figures give a sense of machine variability.

The [Mercury–Saturn timing audit](MERCURY-SATURN.md) separates orbital, search and fixture error.
