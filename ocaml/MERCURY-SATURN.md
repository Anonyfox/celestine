# The 2023 Mercury–Saturn sextiles

On May 19 the two bodies were separating at just 0.2669° per day. At the
reference epoch the previous rewrite put Mercury 0.2275″ too low and Saturn
0.3584″ too high in true longitude. Nutation cancels from their difference.
The relative error was −0.5859″, equivalent to a crossing 52.68 symbolic
seconds late. The published linear fixture gives 52.70 seconds.

The [audit](js/audit-mercury-sextiles.mjs) uses four original geocentric
Horizons quantity 31 samples around each crossing. It interpolates the two
longitudes separately and bisects their residual against 60°. Compared with
the cubic crossing, the published linear fixture differs by at most 0.016 s.
A fresh JPL query at the three cubic roots gives a largest remaining residual
equivalent to 0.033 s. Horizons prints seven decimal places of longitude.
These checks resolve the source of a many-second discrepancy without claiming
that the cubic roots are exact to the numerical precision of the solver.

## Timing

Dates identify symbolic TT epochs. Positive errors are late. The signed target
times below come directly from the progressed event API compared with the
independently mapped reference. The secondary, minor and tertiary rates are
1, 27.321582 and 12 symbolic UT days per 365.25 target UT days, respectively.

| Symbolic date | Previous symbolic error | Current symbolic error | Secondary target | Minor target | Tertiary target |
| --- | ---: | ---: | ---: | ---: | ---: |
| 2023-04-05 | +6.925 s | +3.503 s | +21 m 19 s | +46.83 s | +1 m 47 s |
| 2023-05-12 | −28.957 s | −4.691 s | −28 m 33 s | −62.71 s | −2 m 23 s |
| 2023-05-19 | +52.682 s | +1.899 s | +11 m 33 s | +25.38 s | +57.79 s |

Before the fix, the May 19 target errors were +5 h 20 m 42 s, +11 m 44 s and
+26 m 43 s. The event solver's final angular residual divided by the local
rate was within 0.00005 symbolic seconds on both versions. Applying the
progression mapping to the ordinary event root reproduced the reported
target UT on all three passes. Solar arc has no isolated moving-pair sextile.

## Ephemeris change

The [Mercury generator](gen/mercury/series.py) selects 126 VSOP87D terms by
their largest weighted contribution over the supported measurement span.
Radial terms use Mercury's mean distance to express their weight on the same
scale as angular terms. The selection uses the orbital series alone.

The [alignment script](gen/outer-planets/alignment.py) compares independent
simultaneous geocentric geometric vectors from VSOP87E and DE440 on 8,192
uniform epochs across four centuries. Mercury uses the measured constant
longitude offset (−0.08066031″). Jupiter and Saturn share an offset of
−0.20738301″ at J2000 and a drift of −0.1711276″ per century. Outside two
centuries on either side of J2000, the offset stays at the endpoint value.
This is an empirical model correction. Neither its coefficients nor the term
ranking use the three event times. Sharing the giant-planet rotation preserves
their relative aspects, latitude and distance. Correcting Saturn alone in an
earlier experiment increased the worst Jupiter–Saturn timing error to 88.8 s.

On the existing 176 Mercury, 123 Saturn and 123 Jupiter epochs, maximum
mean longitude error changes from 1.119″ to 0.720″, 0.491″ to 0.279″ and
0.735″ to 0.395″ respectively. The [separate irregular-date catalog](ACCURACY.md)
checks latitude, range and speed on native OCaml and generated JavaScript as well.

## Reproduction

Run `npm --prefix ocaml/js run build` then `node ocaml/js/audit-mercury-sextiles.mjs`.
Add `--live` to requery [JPL Horizons](https://ssd.jpl.nasa.gov/horizons/)
at the cubic epochs. The normal regression suite uses the original offline
samples. No fixture was regenerated.

To reproduce the alignment, put [de440.bsp](https://ssd.jpl.nasa.gov/ftp/eph/planets/bsp/de440.bsp)
and VSOP87E.ear, VSOP87E.mer, VSOP87E.jup and VSOP87E.sat from the
[pinned VSOP87 distribution](https://github.com/ctdk/vsop87/tree/faa11898fc4c683e068fc056a9a68c71534e0d42)
in one directory and run
`uv run --with numpy --with jplephem python ocaml/gen/outer-planets/alignment.py DIRECTORY`.
The script checks file hashes. These are development tools and data.

## Cost of the correction

Median microseconds per call from ten interleaved rounds. Each cell gives
main JS / previous rewrite JS / corrected rewrite JS. The last column gives
native OCaml before / after during the Node 24 run.

| Workload | Node 20 | Node 24 | Native |
| --- | ---: | ---: | ---: |
| Mercury position | 5.707 / 2.068 / 2.157 | 5.558 / 2.083 / 2.114 | 0.914 / 0.914 |
| Mercury with speed | 11.680 / 3.533 / 3.676 | 11.454 / 3.570 / 3.659 | 1.659 / 1.642 |
| Ten positions | 41.327 / 31.748 / 30.757 | 39.354 / 29.493 / 30.270 | 21.587 / 21.673 |
| Ten with speeds | 66.958 / 39.379 / 39.552 | 65.546 / 38.288 / 39.107 | 26.131 / 27.003 |

The complete ephemeris import decreased from 102,373 to 102,220 gzip bytes.
The trigonometric kernel uses the same polynomial on both targets. Inlining
hints let the native compiler avoid boxed intermediate floats while keeping
the emitted JS small. The CPU numbers are local measurements.

## Which body moves the secondary date?

At the independent May 12 crossing the apparent true-of-date longitudes exceed
Horizons quantity 31 by 0.069619″ for Mercury and 0.121936″ for Saturn.
The signed Mercury-minus-Saturn speed is −0.267680°/day. Dividing each
longitude residual by that relative speed, with opposite signs for the two
bodies, gives their first-order contributions to the crossing time. One
symbolic second corresponds to 365.25 secondary target seconds.

| 2023 pass | Mercury contribution | Saturn contribution | Measured secondary target error |
| --- | ---: | ---: | ---: |
| April 5 | +4.99 min | +16.33 min | +21.32 min |
| May 12 | +38.00 min | −66.55 min | −28.55 min |
| May 19 | −49.19 min | +60.75 min | +11.56 min |

Positive means late. The sum reproduces the measured secondary date within
0.1 target seconds on every pass. The individual contributions depend on
using the same apparent longitude convention for both comparisons. A common
rotation cancels in the relative angle. A direct Horizons query at the cubic
May 12 epoch gives +38.03 and −66.39 target minutes, or about 28 m 21 s
early. The 12-second difference in target time corresponds to 0.0323 symbolic
seconds. The offline table uses the cubic reference consistently across passes.

Two alternate calibrations illustrate why the production ephemeris stayed
unchanged. Ranking the same 126 Mercury harmonics by their span-weighted RMS
amplitudes brought May 12 to +1.277 symbolic seconds but increased May 19
from +1.899 to +3.425 seconds. Fitting the shared Jupiter/Saturn rotation to
apparent mean-of-date DE440 directions reduced all three timing errors, yet
the independent Saturn catalog maximum rose to 0.292002″ against a 0.279″
ceiling. Neither candidate meets the existing precision contract.
