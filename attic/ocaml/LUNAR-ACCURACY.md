# Lunar directions against DE440

Each study samples every calendar year from 1800 through 2199 across six WGS84 observers. The first study draws 24 dates per year, one from each equal part of the year. After using those 9,600 dates to compare candidate models, a separate seed and 32 dates per year provide an additional 12,800-date confirmation set. The model was selected before its confirmation scores were read. Both comparisons use fixed epochs, independent of the lunar phase or motion and of the 2006 Arctic event.

Skyfield 1.54 and DE440 provide apparent directions with light time, aberration and deflection. The geocentric comparison uses the mean ecliptic and equinox of date. Range uses simultaneous geometric Moon–Earth distance in kilometres. The topocentric vector comparison uses the true equator and equinox of date. Each angular error is the shorter great-circle distance between the unit directions. The terrestrial and celestial coordinates use the same TT and reference UT1 in the main table.

Greenwich, Atacama and an equatorial site contribute the ordinary observing directions. The others cover 88.8989° N, 86.85° S and the South Pole. Each site has the same number of samples.

## The Arctic triple crossing

At 88.8989° N on 2006-01-04, an error of 0.001″ near the middle crossing corresponds to about one second of event time. The previous Moon combined the Meeus mean longitude of date and leading amplitudes with supplementary ELP/MPP02 harmonics. Its geocentric geometric longitude at the middle reference instant was 0.481″ low. Applying lunar light time changed that discrepancy by less than 0.0004″.

The revised Moon uses the lunar-laser-ranging adjustment, including the fundamental arguments and main amplitudes, from ELP/MPP02. General precession carries the lunar mean longitude into the equinox of date. The analytical angular rates use the same polynomials. The retained harmonics have amplitude cutoffs of 0.020″ in longitude, 0.010″ in latitude and 8 m in range. The T0 perturbations use linear phases, and the main terms use the compact eccentricity approximation for secular amplitude changes. The model stores phases and rates at 65,536 integer units per turn and turn/century. Delaunay keys and nearby frequencies share a delta-coded stream. Computational work stays in the lunar and observer kernels. [Pinned ELP/MPP02 reference equations and tables](https://github.com/ytliu0/ElpMpp02/tree/e25e08f6082a3f3211b3d14e062d935558ad3ea6)

| Crossing | Previous altitude error | Revised altitude error | Previous TT error | Revised TT error |
| --- | ---: | ---: | ---: | ---: |
| First rise | −0.21824″ | +0.02897″ | +99.24 s | −12.24 s |
| Set | −0.21828″ | +0.02860″ | −212.51 s | +28.48 s |
| Second rise | −0.21800″ | +0.02854″ | +113.33 s | −16.39 s |

At the middle DE440 root, replacing one coordinate at a time gives the following signed contributions. Ordering is longitude, latitude, geometric range and clock. The last row collects the remaining frame and observer differences. Positive means the computed Moon was too high.

| Contribution to altitude | Previous | Revised |
| --- | ---: | ---: |
| Lunar longitude | −0.194603″ | −0.009644″ |
| Lunar latitude | −0.012482″ | +0.050364″ |
| Geometric range | −0.000508″ | −0.000494″ |
| TT-to-UT1 offset | −0.012607″ | −0.012607″ |
| Remaining frame and observer terms | +0.001917″ | +0.000981″ |

Diurnal aberration also corrected the separation between upper and lower meridian timings at ordinary latitudes. On the Mauna Kea lunar passage fixture, maximum UT1 error fell from 0.05830 s to 0.01505 s. The TT maximum rose from 0.03219 s to 0.04104 s, within the original 0.045 s limit. The Sun's high-latitude grazing pair and seasonal polar rise retain their previous 0.44844 s and 1.42981 s maxima.

Eclipse timing exposed another geometric difference. Minimizing the apparent Moon–shadow angular separation instead of transverse distance in Earth radii moves the independently computed July 2020 lunar maximum by 9.75 seconds. Across 29 NASA lunar eclipses the DE440 angular calculation has median/max absolute differences of 0.35/1.48 s, compared with 1.57/9.84 s using transverse distance. The library still computes gamma in Earth radii. All 56 global eclipse cases retain their classification, gamma and magnitude limits. [NASA lunar eclipse quantities](https://eclipse.gsfc.nasa.gov/OH/OHres/LEfigurekey.html)

## Independent confirmation

Angular values are arcseconds. The two columns in each pair compare the preceding rewrite with the selected model.

| Quantity | Samples | Previous RMS | New RMS | Previous 95th | New 95th | Previous max | New max |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Geocentric direction | 12,800 | 0.6958 | 0.2564 | 1.2456 | 0.5066 | 2.8462 | 1.1756 |
| Geocentric longitude | 12,800 | 0.6822 | 0.2481 | 1.2400 | 0.4997 | 2.8541 | 1.1797 |
| Geocentric latitude | 12,800 | 0.1439 | 0.0666 | 0.2603 | 0.1319 | 0.6003 | 0.3948 |
| Geometric range (km) | 12,800 | 0.0948 | 0.0691 | 0.1832 | 0.1378 | 0.3840 | 0.3006 |
| Equatorial direction, ordinary sites | 38,400 | 0.7268 | 0.2599 | 1.3200 | 0.5091 | 3.1852 | 1.1917 |
| Equatorial direction, polar sites | 38,400 | 0.6968 | 0.2598 | 1.2462 | 0.5084 | 2.8592 | 1.1753 |
| Horizontal direction, ordinary sites | 38,400 | 0.7085 | 0.4534 | 1.2599 | 0.9310 | 2.7201 | 1.5021 |
| Horizontal direction, polar sites | 38,400 | 0.6778 | 0.4533 | 1.1678 | 0.9307 | 2.3987 | 1.4696 |
| Altitude, all sites | 76,800 | 0.4053 | 0.2511 | 0.8619 | 0.5754 | 2.4360 | 1.4796 |

The first 9,600-date sample measured geocentric maximum error of 2.2512″ before and 1.0853″ after. Across its 57,600 topocentric equatorial directions the corresponding maxima were 2.6007″ and 1.1126″.

On the independent confirmation set, the largest matched-UT1 horizontal residual was 1.5021″ on 2184-04-10 at 01:08:59 TT. The observer was at the equator, 118° E and 45 m elevation. DE440 put the Moon at altitude 55.11736° and azimuth 88.31723°. Its computed altitude was 1.4796″ higher. Geocentric range was 0.1124 km longer at roughly 357,865 km. At that distance the maximum parallax change from the range error alone is under 0.0012″. The independent largest range discrepancy was 0.3006 km on 1810-09-15. The first study's largest horizontal residual was 1.5802″ over Atacama on 2191-09-07.

## Earth rotation and observing time

The ordinary TT-only observing function converts TT to UT1 with its own ΔT model. Across the four centuries it differs from Skyfield’s UT1 by up to 23.50 seconds. With independent UT1 predictions the final horizontal-direction maximum is 358.17″. Over 1972–2020 the maximum clock difference is 0.082 seconds and the overall horizontal maximum is 1.48″. The public `observerAtInstant` API accepts the reference UT1 for the matched comparisons above.

## Reproduce

Use Python 3.13 with Skyfield 1.54, NumPy 2.4.4 and jplephem 2.24, plus a local JPL DE440 kernel. The generator verifies the kernel hash. The archive is local measurement data and the scorer reads a built public ESM dist.

```sh
python ocaml/gen/horizon/lunar_holdout.py shoulder de440.bsp ocaml/js/dist
python ocaml/gen/horizon/lunar_holdout.py generate de440.bsp study.npz
python ocaml/gen/horizon/lunar_holdout.py generate de440.bsp confirmation.npz --strata 32 --seed 66119831
python ocaml/gen/horizon/lunar_holdout.py score study.npz ocaml/js/dist
python ocaml/gen/horizon/lunar_holdout.py score confirmation.npz ocaml/js/dist
python ocaml/gen/horizon/lunar_holdout.py subset study.npz ocaml/test/horizon/de440-lunar-directions.json
```

The standard JS suite checks the matched UT1 equatorial and horizontal directions at 24 fixed date/site pairs from the first study. The routine test has no Python or kernel dependency. [Independent horizon fixtures](test/horizon/README.md)

### Latitude refinement after the solar-arc audit

The improved solar direction exposed a lunar-latitude contribution to the
2029-12-05 eclipse magnitude. Retaining latitude harmonics down to 0.005″
restored the original eclipse magnitude limit. On the existing 12,800-epoch
DE440 confirmation set, geocentric latitude RMS fell from 0.06657″ to
0.04229″ and maximum error from 0.39479″ to 0.23861″. With the revised
observer obliquity, altitude RMS at common UT1 across 76,800 directions
fell from 0.25109″ to 0.24714″. All 56 eclipse cases retain their existing
epoch, classification and magnitude checks.
