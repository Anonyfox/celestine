# Analytic ephemeris

**Research specification on ocaml-rewrite.** The installed OCaml and Melange builds still use centered samples on several paths. The most serious known failure is a false Chiron retrograde. Replacing the stencil alone would leave its cause in the position model.

See the [binary64 and deployed coefficient audit](Verification.md) for the current proof boundary and the proposed continuity repairs.

## What Lean checks

Time is TT Julian days. A dot denotes differentiation with respect to the reception day. Angular velocity is the derivative of a local continuous longitude in degrees per day. Displaying an angle in [0,360) introduces a cut even when the ray varies smoothly.

| Module | Checked result or construction |
| --- | --- |
| [Analytic](Celestine/Analytic.lean) | Differentiation of arithmetic and trigonometric expression trees to arbitrary order. Local curves propagate domain conditions. The atan2 lift follows the same ray near the anchor with rate (xẏ − yẋ)/(x²+y²). Kepler's equation has a positive Newton denominator for absolute eccentricity below one. |
| [Apparent](Celestine/Apparent.lean) | Spherical Jacobian, norm rate, precession, solar FK5 and aberration, annual and stellar aberration, finite-distance bending, 13 nutation terms, interpolation and display. |
| [OrbitLaws](Celestine/OrbitLaws.lean) | VSOP spherical and barycentric series, carriers, polynomial bands, direct and delayed targets, both range iterations, giant alignment and the outer transition. The six-term velocity is only a displacement approximation. Its own derivative contributes to the final rate. |
| [LunarLaws](Celestine/LunarLaws.lean) | Lunar range and argument retardation, full second derivative of the variable-amplitude waves, unretarded perturbations, nodes and apsides. |
| [SmallOrbits](Celestine/SmallOrbits.lean) | Selected Newton iterations, moving elements, normalized Clenshaw patches, exterior conics and blends, Pluto harmonics and both tapered corrections. |
| [Catalogue](Celestine/Catalogue.lean) | All 21 branches in mean and true frames. The analytic result preserves position when speed is disabled. The rate theorem requires regularity of primitive operations. For the Moon and six lunar points the proof discharges that requirement. |
| [Tangents](Celestine/Tangents.lean) | Reuse velocity for Fourier jerk, Horner jerk, Clenshaw tangent, moving-frame spin and geometric lunar elements. |
| [Observer](Celestine/Observer.lean) | Separate UT and TT, obliquity, geodetic position, parallax, diurnal aberration, local projections, separation, disk and horizon conventions, lunar phase. Checks include the shared east shift, residual rate and illumination bounds. |
| [SpeedBounds](Celestine/SpeedBounds.lean) | Finite elliptic Newton regularity, conversion from eccentric-anomaly and tangent residuals to rate error, projected angular error, sufficient separation from a station to certify the sign. |

The corrections are composed through the derivative rules of each primitive. A selected local expression is smooth wherever its primitive conditions hold. Proving that an independently reselected model coincides with that expression in a neighborhood is a further obligation. This matters at clamps, table switches, Newton iteration count changes and angle ties. A lifting theorem for wrapping does not resolve a physical position jump.

Two derivative terms are particularly easy to lose.

* For a wave A sin P, the second derivative is (A″ − A P′²) sin P + (2 A′ P′ + A P″) cos P. The current lunar acceleration accumulates only −A P′² sin P for the Delaunay waves and omits the mean polynomial acceleration. The delayed longitude L − d L′ has rate (1 − d′)L′ − d L″.
* With origin epoch a, emission epoch b and h = b − a, the quadratic position is p(a) + h p′(a) + h² p″(a)/2. Its rate is b′(p′(a) + h p″(a)) + a′ h² p‴(a)/2. The last term vanishes when h is zero. A constant-amplitude carrier supplies p‴ = −ω²p′. The stellar correction must differentiate the original geometric distance using the original ray even when the direction has been bent.

These identities differentiate the adopted approximation. See [NAIF's aberration-corrected state definition](https://naif.jpl.nasa.gov/pub/naif/toolkit_docs/FORTRAN/spicelib/spkez.html) and [NIST's polynomial derivative identities](https://dlmf.nist.gov/18.9).

## A counterexample in the packed coefficients

[joins.py](joins.py) independently decodes all 15 small-body fits. It checks endpoint sums and physical slopes with exact fractions, accounting for the width of each patch. For Chebyshev mode n, the value at ±1 is (±1)ⁿ and the normalized slope is n²(±1)ⁿ⁺¹. The physical slope multiplies this by 2/width.

| Set | Joins | Longitude value mismatches | Latitude | Radius | Slope mismatches per axis |
| --- | ---: | ---: | ---: | ---: | ---: |
| Five central fits | 402 | 375 | 361 | 369 | 402 |
| Ten exterior fits | 916 | 0 | 0 | 0 | 0 |

At JD 2451596.5 the two radius residuals are 9789 and 9759 quanta of 0.000008 AU. The difference is −0.00024 AU or −35,903.49 km. [Joins.chiron_jump](Celestine/Joins.lean) evaluates the two integer lists and proves failure of differentiability for any continuous shared base. The [deployed certificate](Verification.md#continuity-of-the-five-small-bodies) now checks the actual byte string with a Lean decoder, in addition to the Python decode.

Light time moves the failure to a later reception epoch. At JD 2451596.5582 TT, native and both Node builds give −0.0257182297°/day and retrograde. Longitude with speed differs from longitude without speed by 0.298045″. [inspect_chiron.py](inspect_chiron.py) uses seven fresh geocentric Horizons LT+S vectors, rotated to mean ecliptic of date with ERFA. Half-widths 0.005, 0.001 and 0.0001 day yield +0.057066730, +0.057066714 and +0.057066860°/day. These data identify the sign independently of the fit.

## Repair experiments

1. [Projection](Celestine/Projection.lean) separates even and odd modes. Under fixed endpoint constraints the minimum squared coefficient change has the form α + βn² within each parity. The proof gives the exact excess cost for any competitor. [Averaging adjacent endpoints and projecting](repair_experiment.py) closed every central join but increased maximum longitude error from 1.874″ to 2.492″ on 1,628 diagnostic states. This approach was rejected.
2. [Lattice](Celestine/Lattice.lean) derives the integer divisibility conditions for modes 0 through 3. [The refit](fit_experiment.py) uses a geometric heliocentric Horizons state every four TDB days from JD 2378488.5 through 2524604.5, 36,530 states per body. The mean element laws are unchanged. The refit uses cubic Hermite interpolation of those states and analytic element velocities. The time argument approximates TDB by the same numeric TT JD. The central fits extend beyond both four-day blend regions.
3. The first mesh uses degree 14. The search compares 12 combinations of initial subdivision and degree per body. It accepts a smaller payload only when all six position and velocity maxima on the training grid stay within the initial values. The selected fits have 866 patches in total. Coefficient quantum is 2 × 10⁻⁷ in the scaled coordinates.
4. [Certificate](Celestine/Certificate.lean) proves integer Clenshaw evaluation of endpoint values and tangents, C¹ matching across unequal widths, and the derivative of the piecewise correction at a delayed crossing. [Certify](Certify.lean) runs those integer comparisons on 2,583 scalar joins after independent decoding of the candidate. It also checks exact recovery of the omitted coefficients. This executable check uses the Lean evaluator. The theorem is general, with coefficient equality and the cross-multiplied slope equality as its hypotheses.

The independent evaluation uses three fractional dates per original patch (0.037191, 0.381966011, 0.946083), excluding any coincident training dates and dates outside the candidate interval. All 1,216 retained states are held out of coefficient estimation and mesh selection. Both samples come from Horizons. This checks interpolation against a numerical ephemeris, without establishing observational truth.

| Geometric heliocentric coordinate | Current maximum | Candidate maximum | Current RMS | Candidate RMS |
| --- | ---: | ---: | ---: | ---: |
| Longitude, arcsec | 0.94127 | 0.25561 | 0.21492 | 0.05220 |
| Latitude, arcsec | 0.60105 | 0.30995 | 0.16370 | 0.04490 |
| Range, km | 12,799.0 | 480.0 | 990.2 | 86.2 |
| Longitude rate, arcsec/day | 0.06251 | 0.01534 | 0.00997 | 0.00206 |
| Latitude rate, arcsec/day | 0.03044 | 0.01436 | 0.00691 | 0.00145 |
| Range rate, km/day | 82.31 | 16.39 | 15.68 | 2.41 |

Central coefficient strings occupy 24,216 bytes today, 50,682 with the first refit and 50,370 after the mesh search. Reconstructing the two lowest modes per axis within each eight-patch block gives a 44,024-byte Rice stream by bit count including padding. This excludes metadata, decoder, and bundle compression. The compact wire layout has no runtime implementation yet.

## Unchanged executable baseline

Apple arm64, main c71bcc7e9572, Node 20.20.2 and 24.14.1, 12 balanced rounds per Node version, native release wall time. These measurements cover the current executables only. The proof work added zero runtime bytes. Units are median microseconds per call.

| Workload | Main 20 | Rewrite 20 | Native | Main 24 | Rewrite 24 | Native |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Chiron, position | 5.093 | 2.062 | 1.318 | 4.857 | 1.907 | 1.272 |
| Chiron, speed enabled | 10.699 | 3.153 | 2.093 | 10.046 | 3.064 | 2.031 |
| Ten, position | 52.760 | 24.139 | 14.656 | 49.795 | 21.916 | 14.353 |
| Ten, speed enabled | 85.611 | 29.504 | 17.734 | 78.977 | 26.626 | 16.964 |
| Catalogue, position | 60.794 | 31.656 | 20.140 | 57.629 | 29.546 | 19.143 |
| Catalogue, speed enabled | 99.745 | 44.069 | 26.747 | 91.111 | 38.672 | 25.383 |

The full Ephemeris entry remains 230,239 minified and 166,546 gzip bytes. Across the existing 301-row apparent-place catalogue the largest longitude and longitude-speed errors were 3.25166″ (Uranus) and 0.15063″/day (Moon). The catalogue missed the false retrograde above.

## Reproduction

Run from the root with the preview built and Lake on PATH. The Python experiments cache Horizons responses under .cache and leave shipped data untouched. Run the last four commands with each Node version.

```sh
(cd formal && lake build)
python3 formal/joins.py
uv run --python 3.13 --with numpy formal/repair_experiment.py
uv run --python 3.13 --with numpy --with scipy formal/fit_experiment.py --search
node ocaml/js/audit-accuracy.mjs
uv run --python 3.13 --with numpy --with pyerfa formal/inspect_chiron.py
node ocaml/js/bench-ephemeris.mjs --bodies Mercury,Moon,Pluto,Chiron,Ten,Catalog
node ocaml/js/size-ephemeris.mjs
```

## Remaining obligations

The finite certificates now cover the deployed packed streams, selected decoded tables, and proposed small-body endpoints. The exact-real laws still require proofs for all selectors, geometric nondegeneracy and binary64 error through the full chain of range, deflection, rotations, inverse trigonometry and angle reduction. The local sign test requires a numerical error bound smaller than the magnitude of the reported speed. No uniform nonzero speed margin exists at stations. The observer formulas specify additional geometry without a complete correctness proof for each public field. The model-to-executable correspondence and end-to-end accuracy, speed and size of a future analytic build remain unverified. No OCaml or generated JavaScript was changed for this experiment.
