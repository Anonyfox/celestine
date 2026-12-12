# Audit of date-dependent corrections on ocaml-rewrite

The production and generator review covered native OCaml, the JS bindings,
the data generators, and the original generators for tables repacked from main.
The numerical checks below exercise the built public JS package. All errors are
observed on the specified samples. A check at new Horizons epochs is independent
of a fitting grid, but Horizons and DE440 share ephemeris data. Swiss Moshier
and the NASA eclipse catalogues supply separate model comparisons.

## Findings

**The audited five small-body fallbacks lost accuracy abruptly.** The current rewrite closes these joins. The [replacement measurements](bench/propagation/README.md) compare continuous fits and one-state propagation against independent Horizons dates.

The dispatch in
[Ephemeris](lib/ephemeris.ml) selects fitted or Keplerian positions at the
observation epoch. The inherited small-body fit uses a regular Horizons
vector grid. The [fitter](../scripts/chiron/fitlib.py) chooses segment lengths
on training rows and constrains segment endpoints. The rewrite repacks the
resulting coefficients losslessly. Its fallback has no continuity constraint.
Below are absolute geocentric longitude errors against fresh Horizons vectors,
0.01 day (14.4 minutes) on either side of the two dispatch boundaries.

| Body | Before JD 2378497 (outside) | After (inside) | Before JD 2524594 (inside) | After (outside) |
|---|---:|---:|---:|---:|
| Chiron | 25.212° | 0.732″ | 0.046″ | 11.987° |
| Ceres | 0.572° | 0.051″ | 0.026″ | 0.323° |
| Pallas | 0.0077° | 0.314″ | 0.021″ | 0.740° |
| Juno | 0.280° | 0.104″ | 0.091″ | 0.437° |
| Vesta | 0.079° | 0.099″ | 0.095″ | 0.458° |

Handling the boundary explicitly in event search prevents interpolation across
the jump. It cannot restore physical accuracy to a chart just outside the fit.

**Solar hybrid classification misses an interior sign change.** The independent
1901–2000 catalogues contain 228 solar and 229 lunar eclipses. The rewrite
found all 457 without extras and classified 456 correctly. For 1986-10-03,
NASA and Swiss Moshier both give hybrid. Celestine gives annular and reports
magnitude 0.99999797. The [classifier](lib/eclipse.ml) compares the signed
inner-cone radius at greatest eclipse with the two limbs of the central
track. A one-second scan using the **same shipped Sun and Moon** and a direct
axis–ellipsoid intersection measured +3.54 m at greatest eclipse and −3.89 m
44 seconds later. The sign change exists in the model. A general fix must
consider extrema along the central track. A date-specific correction or a
different lunar radius would conceal this defect.

| Quantity | Solar maximum error | Lunar maximum error |
|---|---:|---:|
| Greatest eclipse, TT seconds | 1.788 | 3.117 |
| Gamma, Earth equatorial radii | 0.0000745 | 0.0001366 |
| Magnitude | 0.0000962 | 0.0002602 |

The catalogue rounds gamma and magnitude to four decimals. A 0.000025 solar
magnitude limit on selected 2026–2028 fixtures cannot be interpreted as a
global physical bound. [NASA solar catalogue](https://eclipse.gsfc.nasa.gov/SEcat5/SE1901-2000.html)
and [NASA lunar catalogue](https://eclipse.gsfc.nasa.gov/LEcat5/LE1901-2000.html).

## Which corrections generalized?

- **Mercury and the gas-giant rotation.** The [alignment generator](gen/outer-planets/alignment.py)
  uses 8,192 geometric epochs. Removing Mercury's −0.08066031″ correction
  increased fresh apparent longitude RMS from 0.161″ to 0.186″. Jupiter and
  Saturn use their shared rotation only on the fallback path and during the blend.
  Removing it on two 20-epoch samples outside the blend raised Jupiter's RMS
  from 0.092″ to 0.111″ on the early side and from 0.148″ to 0.617″ on the
  late side. Saturn went from 0.055″ to 0.176″ and from 0.159″ to 0.404″.
  Early Jupiter's *maximum* slightly favored removing it (0.203″ vs 0.217″).
- **Pluto's historical and future corrections.** The [generator](gen/pluto/fit.py)
  fits a harmonic orbit over the central interval and two tapered Chebyshev
  residuals over extended intervals. Against DE440 at 2,048 new stratified
  epochs per extension, enabling the taper reduced heliocentric longitude RMS
  from 1,348″ to 0.0368″ on the historical side and from 1,279″ to 0.0227″
  on the future side. This particular ablation uses the Pluto-system barycentre,
  the geometric training target. The geocentric **body-centre** check below
  includes the distinction between those targets.
- **Neptune, Jupiter and Saturn.** These are empirical geometric surrogates.
  Neptune uses geometric body-centre vectors. Jupiter and Saturn combine
  planetary-system trajectories with separately fitted satellite reflex
  motion. All three are coupled to the Earth model used to translate their
  training vectors. A future change to that Earth model needs a joint
  check. New body-centre position and rate measurements supported all three.
  [Neptune generator](gen/neptune/fit.py) and [gas-giant generator](gen/giants/fit.py).
- **Solar and lunar series.** Term selection uses physical amplitudes and the
  supported time span. The [previous solar audit](PROGRESSIONS.md#solar-arc-search-profile)
  has a separate 4,096-epoch DE440 sample. On a new 1,200-epoch lunar sample,
  geometric longitude RMS/max were 0.250″/0.859″. Across 7,200 observer
  directions, common-UT1 altitude RMS/max were 0.250″/1.356″. Using modeled
  TT-to-UT1 throughout the four centuries instead gave a maximum altitude
  difference of 353″. Historical and future Earth rotation are separate
  sources of error. The Skyfield extrapolation itself is a prediction.
- **Previously consulted validation data.** The May Mercury–Saturn passes,
  solar/lunar charts, eclipse magnitudes and grazing solar events influenced
  development choices. The [Mercury–Saturn record](MERCURY-SATURN.md) documents
  candidate models rejected after inspecting the passes and catalogue.
  The inherited small-body generator also records [an earlier overfit](../scripts/chiron/ASTEROIDS.md)
  discovered on validation data. Those cases are valuable regressions. Reusing
  them for model selection removes their status as blind validation.

## Fresh catalogue measurements

48 stratified TT epochs per body over 1800–2200, seed 8149327. The API was
evaluated at TT. Horizons supplied geocentric LT+S vectors at corresponding
TDB epochs, except for Jupiter and Saturn, where observer quantity 45 preserves
the production solar-deflection convention. ERFA supplied the IAU 1976/1980
mean-of-date rotation. The seven rate checks used twelve other epochs per
body and a centred 0.01-day span. [Horizons reference conventions](https://ssd.jpl.nasa.gov/horizons/manual.html).

| Body | Longitude RMS (″) | Longitude max (″) | Latitude max (″) | Rate max (″/day), where measured |
|---|---:|---:|---:|---:|
| Sun | 0.0331 | 0.0621 | 0.0224 | |
| Moon | 0.4601 | 1.0910 | 0.1603 | |
| Mercury | 0.1613 | 0.4628 | 0.2878 | 0.05292 |
| Venus | 0.0840 | 0.1508 | 0.0779 | |
| Mars | 0.1677 | 0.9750 | 0.0696 | 0.00311 |
| Jupiter | 0.00377 | 0.01074 | 0.00339 | 0.000686 |
| Saturn | 0.00206 | 0.00752 | 0.00228 | 0.000620 |
| Uranus | 1.0184 | 2.3382 | 0.6083 | |
| Neptune | 0.00140 | 0.00316 | 0.00207 | 0.000118 |
| Pluto | 0.0879 | 0.1970 | 0.0929 | 0.06470 |
| Ceres | 0.2512 | 0.7016 | 0.5419 | |
| Pallas | 0.1740 | 0.3918 | 0.4106 | |
| Juno | 0.1881 | 0.5863 | 0.2899 | |
| Vesta | 0.2968 | 0.7546 | 0.4883 | |
| Chiron | 0.2194 | 0.7320 | 0.2655 | 0.00247 |

The Moon, Venus and Mars longitude maxima exceed their respective 0.800″,
0.141″ and 0.419″ mean-longitude regression limits on the existing catalogue.

## Other modules and limits of the audit

- Time intentionally uses dated USNO knots, era polynomials and continuity
  joins inherited from main. Across 1,301 epochs in 1973–2023, ΔT differed
  from Skyfield's bundled Earth-rotation data by 0.0344 s RMS and 0.1040 s
  maximum. Underlying Earth-orientation observations can share provenance.
  Future ΔT has no observational ground truth. TZif transitions are dated
  inputs supplied by a caller.
- All seven Houses systems were checked on 160 new frames, including 32 polar
  ones. Swiss used Porphyry for the rewrite's documented polar Koch and
  Placidus fallback. Maximum same-frame cusp difference was 0.000833″
  (Placidus). The other six stayed below 0.000000002″.
- Event search contains empirical stride choices, modern-interval switches,
  and numerical tolerances for near-touches. On 24 new two-year searches,
  six-hour sampling and independent bisection found the same 156 stations and
  relative crossings, at most 0.026 s apart. This tests solver behavior with
  the same ephemeris. Unsampled tangencies or extremely close pairs remain
  possible. The progressions formulas use symbolic clock ratios by definition.
- Zodiac subdivisions, aspect definitions and pattern topology, chart
  assembly, house placement, and progression mappings were reviewed for
  date-conditioned corrections. No fixture-date override was found. These
  are mainly definitions and composition. The audit does not independently
  validate every chart combination, occultation contact, local visibility
  interval, derived lunar point, or native/JS numerical difference.

## Reproduction

From the repository root, build the rewrite package, then run:

```sh
uv run --python 3.11 --with numpy --with pyerfa --with skyfield==1.54 --with pyswisseph==2.10.3.2 python ocaml/gen/accuracy/rewrite_audit.py planets rates fallback eclipses houses civil shadow pluto
node ocaml/gen/accuracy/search_grid.mjs
python ocaml/gen/horizon/lunar_holdout.py generate .cache/mercury-sextiles/de440.bsp .cache/rewrite-audit/moon.npz --strata 3 --seed 418609
python ocaml/gen/horizon/lunar_holdout.py score .cache/rewrite-audit/moon.npz ocaml/js/dist
```

The optional Pluto and lunar checks use the repository's SHA-verified DE440
kernel at the path above. The lunar script requires NumPy and Skyfield.
Reference requests use only body identifiers, conventions and epochs. Raw
network responses are cached under the ignored `.cache/rewrite-audit/`.
