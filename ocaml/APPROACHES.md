# Apparent close approaches and lunar occultations

Ephemeris measures the angle between the centres of two physical bodies at a TT instant. Events finds local minima of that angle and the contacts of a Moon–target disk overlap. Both accept the existing physical-body catalogue. The optional WGS84 site selects an observer on Earth. Omitting it gives the geocentric angle. The occultation search always takes a site.

```ts
import { asTT } from 'celestine/time';
import { angularSeparation } from 'celestine/ephemeris';
import { findClosestApproaches, findLunarOccultations } from 'celestine/events';

const site = { latitude: 51.4779, longitude: -0.0015, elevation: 0 };
const start = asTT(2459921.5);
const end = asTT(2459922.5);
const degrees = angularSeparation('Moon', 'Mars', start, site);
const minima = findClosestApproaches('Moon', 'Mars', start, end, site);
const contacts = findLunarOccultations('Mars', site, start, end);
```

Native OCaml exposes `Ephemeris.angular_separation ?observer first second tt`, `Events.closest_approaches ?observer first second start stop` and `Events.lunar_occultations target observer start stop`. Every result carries TT, model-derived UT and the apparent centre separation in degrees. Each instant belongs to the half-open interval `[start, end)`. Splitting at immersion can return immersion without the later minimum. Closest approaches include wide local minima as well as conjunctions. Callers can filter by the returned separation.

Contacts are chronological. External ingress and egress bound any disk overlap. Internal ingress and egress bound containment of either disk by the other. This includes annular solar encounters. An exact external or internal tangency produces one graze of that kind. The occultation result includes the closest-centre instant if it falls during the overlap. At an exceptionally shallow graze, changing apparent radii can put that instant outside the overlap. Use the closest-approach query to obtain it independently. Every contact includes the unrefracted altitude of the target centre. Negative altitudes are retained.

## Geometry and search

Ephemeris evaluates both bodies at a shared epoch. Topocentric directions share an observer frame, parallax and diurnal-aberration correction. The angle uses `atan2(|a × b|, a · b)`, which preserves resolution near coincidence and opposition. Contact residuals combine that angle with the two distance-dependent spherical semidiameters. The foreground distance check excludes a Moon behind the target. Radii are mean or equivalent spherical values. A resolved lunar limb profile, planetary oblateness, Saturn's rings, atmospheric refraction and stellar targets are outside this model. Local solar eclipse circumstances retain their established eclipse-specific limb constants and classification. Both searches use the same vector-angle, angular-radius and bracketed contact routines. [Planetary radii](https://ssd.jpl.nasa.gov/planets/phys_par.html) · [Small-body diameter data](https://ssd-api.jpl.nasa.gov/doc/sbdb.html)

Events brackets candidate minima on a TT-anchored grid. The stride depends on lunar motion and whether daily observer parallax enters the calculation. It subdivides chords whose curvature suggests a hidden reversal, splits at fitted ephemeris boundaries and refines on the actual trajectory. A symmetric stencil of squared angular separation improves numerical stability on flat minima. The two limb residuals have separate minima. In particular, two external contacts can occur between adjacent samples with a positive residual at both ends. The search extends past each window edge before assigning individual returned instants to the window.

## Independent accuracy

The generator uses Skyfield and the pinned JPL DE440 kernel. It samples independently, refines centre minima by interval contraction, and bisects limb sign changes. DE440 supplies the Moon, Sun and Mars-system barycentre. For Jupiter–Saturn, the DE440 minima seed independent Horizons Q2 observations of body centres 599 and 699 from the specified observer. A polynomial in squared great-circle separation gives each reference TT. The same fixture suite checks native OCaml and the published JavaScript package.

| Case | Result | Largest TT difference | Largest separation difference at reference TT |
| --- | --- | ---: | ---: |
| 2022 Mars at Greenwich | Four contacts and closest approach | 0.030 s | 0.0432″ |
| Same passage at Sydney | Closest approach, zero contacts | 0.020 s | 0.0382″ |
| Shallow Mars graze | Two external contacts | 0.965 s | 0.0452″ |
| Below-horizon Mars | Four contacts and closest approach | 0.050 s | 0.0388″ |
| Full 2022 Greenwich Moon–Mars scan | All 12 minima | 0.418 s | 0.1369″ |
| 2023 annular solar encounter | Four contacts and closest approach | 0.096 s | 0.1065″ |
| 2024 total solar encounter | Four contacts and closest approach | 1.159 s | 0.4288″ |
| 2020 Jupiter–Saturn, local and geocentric | Both minima | 1.240 s | 0.0008″ |
| 1980–81 Jupiter–Saturn, geocentric | All three minima | 2.969 s | 0.0016″ |

### Jupiter and Saturn

The former 45.573 s residual compared the July 1981 search with a DE440 **system barycentre** minimum. The physical-centre minimum falls about 47.8 s earlier. Satellite motion changes the apparent direction of each planet, and the shallow minimum magnifies small errors in their relative angular velocities.

| Pass | Previous Jupiter contribution | Previous Saturn contribution | Previous public search | Corrected public search |
| --- | ---: | ---: | ---: | ---: |
| 1980-12-31 | −55.7 s | +69.2 s | +13.69 s | −2.97 s |
| 1981-03-04 | +13.9 s | +57.3 s | +71.26 s | +1.76 s |
| 1981-07-24 | +42.6 s | +50.7 s | +93.34 s | +0.81 s |

Positive means late compared with Horizons. The attribution replaces one ray at a time and averages the two substitution orders. It fits local minima to 25 observations per pass. Halving the window changes the reference by up to 0.38 s. The public-search columns use an independently centred fixture window, which accounts for the small differences from the sums. Even after correction the July mixed-ray contributions are about +11.5 s and −10.7 s. At the July reference epoch the remaining longitude errors have the same sign (Jupiter −0.0297″, Saturn −0.0267″). The differential longitude error is 0.0030″. Individual apparent directions therefore have their own catalogue checks.

Ephemeris fits smooth Cartesian orbits to DE440 and superposes the geometric displacement of the planet from its system barycentre measured by Horizons. The solar light-deflection correction precedes aberration and applies in both the mean and true frames. The 1800–2200 model joins the legacy orbit over one year on each end. Independent geometric holdouts measured satellite displacement errors of 1.29 km RMS for Jupiter and 10.83 km RMS for Saturn. Those figures describe only the satellite component. On 123 independent apparent-direction samples per planet, maximum mean-frame longitude/latitude errors were 0.0098″/0.0038″ for Jupiter and 0.0076″/0.0028″ for Saturn. Against the independent true-frame Q31 observations the corresponding maxima were 0.1538″/0.0038″ and 0.1561″/0.0029″. These measurements apply to the sampled epochs. [Horizons quantities 2, 31 and 45](https://ssd.jpl.nasa.gov/horizons/manual.html)

Additional tests independently tune the site latitude to produce internal and external tangencies in the model, perturb each to a hit and a miss, and split searches at exactly returned contact and minimum times.

A separate completeness audit evaluated all 105 distinct pairs in the 15-body physical catalogue at Greenwich for 64 days. An independent ten-minute scan of public observer vectors bracketed all 100 returned minima, with identical counts for every pair.

## Search timings

Median elapsed milliseconds on Darwin arm64. The one-year benchmarks start at JD 2459921.5 TT and cover 365 days. The native columns show separate measurements of the same release executables alongside each Node major. The first implementation already provided both searches and the complete contact result.

| Node | Query | Events | Main geometry control | Initial JS | Optimized JS | Initial native | Optimized native |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 20.20.2 | Greenwich occultation, one day | 5 | — | 1.550 | 1.389 | 1.074 | 0.857 |
| 20.20.2 | Greenwich occultations, one year | 10 | — | 43.816 | 27.251 | 29.603 | 17.943 |
| 20.20.2 | Geocentric approaches, one year | 13 | 20.967 | 18.353 | 7.630 | 12.560 | 4.990 |
| 20.20.2 | Greenwich approaches, one year | 13 | — | 196.630 | 19.643 | 129.568 | 13.295 |
| 24.14.1 | Greenwich occultation, one day | 5 | — | 1.219 | 1.110 | 0.974 | 0.765 |
| 24.14.1 | Greenwich occultations, one year | 10 | — | 34.478 | 21.085 | 25.994 | 15.820 |
| 24.14.1 | Geocentric approaches, one year | 13 | 19.102 | 15.507 | 6.415 | 12.221 | 4.828 |
| 24.14.1 | Greenwich approaches, one year | 13 | — | 170.058 | 17.339 | 128.812 | 12.996 |

### Body-centre benchmark

The 300-day search starts on 1980-12-01 TT and returns three events in every lane. Main at `c71bcc7e9572` uses its published position functions and the independent six-hour scan because it has no closest-approach API. The two rewrite builds use the same event API and search implementation. Elapsed milliseconds per scan on Darwin arm64:

| Node | Main geometry control | Previous JS | Corrected JS | Previous native | Corrected native |
| --- | ---: | ---: | ---: | ---: | ---: |
| 20.20.2 | 12.215 | 13.443 | 6.326 | 6.489 | 4.167 |
| 24.14.1 | 13.779 | 15.358 | 7.078 | 7.521 | 4.905 |

Ephemeris benchmark medians in µs per call, with and without longitude speed, over ten balanced rounds. Native columns report wall time inside the release worker. Node 24 ran more slowly overall in this measurement. Compare implementations within each row.

| Node | Ephemeris workload | Main | Previous JS | Corrected JS | Previous native | Corrected native |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| 20.20.2 | Jupiter positions | 9.769 | 5.985 | 3.406 | 2.244 | 2.048 |
| 20.20.2 | Jupiter with speed | 18.749 | 7.291 | 3.696 | 2.486 | 2.256 |
| 20.20.2 | Saturn positions | 10.884 | 3.812 | 3.413 | 2.496 | 2.151 |
| 20.20.2 | Saturn with speed | 20.245 | 4.182 | 3.674 | 2.787 | 2.343 |
| 20.20.2 | Ten positions | 49.138 | 27.267 | 22.126 | 15.272 | 14.254 |
| 20.20.2 | Ten with speed | 81.057 | 31.063 | 28.567 | 17.641 | 17.006 |
| 24.14.1 | Jupiter positions | 13.714 | 9.100 | 4.303 | 2.933 | 2.738 |
| 24.14.1 | Jupiter with speed | 23.227 | 9.749 | 4.716 | 3.448 | 2.967 |
| 24.14.1 | Saturn positions | 13.869 | 5.571 | 4.413 | 3.291 | 2.822 |
| 24.14.1 | Saturn with speed | 23.753 | 4.545 | 4.910 | 3.673 | 3.166 |
| 24.14.1 | Ten positions | 69.552 | 32.328 | 30.657 | 20.139 | 20.521 |
| 24.14.1 | Ten with speed | 116.240 | 43.017 | 39.040 | 23.804 | 21.463 |

The Node 24 standalone Saturn-with-speed row was slower than the previous rewrite in this run. Both the ten-body workload with speeds and the full three-pass search improved. Use `bench-approaches.mjs … --giants` to repeat the search comparison and `bench-ephemeris.mjs --bodies Jupiter,Saturn,Ten --paired` with the previous build paths for the kernel comparison.

## Bundle size

| Neutral ESM import | Minified bytes | Gzip-9 bytes |
| --- | ---: | ---: |
| Full Ephemeris | 162,761 | 114,490 |
| Full Events | 202,059 | 130,904 |
| angularSeparation | 157,921 | 112,597 |
| findClosestApproaches | 161,319 | 114,210 |
| findLunarOccultations | 164,742 | 115,698 |

The body-centre correction adds 17,987 gzip bytes to full Ephemeris and 17,893 to full Events over the preceding rewrite. The size gates also cover the previous export sets.

## Reproduction

```sh
python ocaml/gen/giants/generate.py   # numpy, jplephem
node scripts/horizons/fetch-fixtures.mjs --rewrite-giant-centres
python ocaml/gen/approaches/fixtures.py /path/to/de440.bsp  # numpy, Skyfield
npm --prefix ocaml/js run build
node ocaml/js/accuracy-approaches.mjs
python ocaml/gen/giants/attribution.py ocaml/js/dist
node ocaml/js/audit-approach-scans.mjs
npm --prefix ocaml/js test
dune build -p celestine @install @runtest
dune build --profile release --build-dir "$PWD/.cache/bench-release" ocaml/bench/approach_bench.exe
node ocaml/js/bench-approaches.mjs FIRST_DIST FINAL_DIST FIRST_RELEASE_WORKER FINAL_RELEASE_WORKER
```

The benchmark takes archived builds of the first feature-complete implementation and the optimized implementation. Its geocentric control builds main from Git and scans main's public Moon and Mars positions at six-hour intervals. Main has no equivalent public event query. Native times are measured inside release-compiled workers and exclude process launch. Each native worker starts fresh for its timing sample. The one-day workload repeats the scan 32 times per sample, and the annual workload runs once per sample. The JavaScript lanes share a process and have an untimed warm-up. Lane order rotates in both directions.
