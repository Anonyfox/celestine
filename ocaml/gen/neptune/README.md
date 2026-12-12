# Neptune-centre geometry and timing

Celestine returns apparent geocentric Neptune-centre positions. Within 200
Julian years of J2000, the target trajectory uses 2,401 geometric
Cartesian vectors in the ICRF frame from [JPL Horizons](https://ssd.jpl.nasa.gov/horizons/)
for Neptune (899) relative to Earth's centre. Both ends of that vector
request use the `nep098_merged` solution. The fit adds the shipped
VSOP87E Earth coordinates to place the target in the same inertial
barycentric frame as the observer. Reception-frame aberration, light time,
precession and optional nutation use the same code as Venus, Mars and Saturn.

Eight degree-18 Chebyshev patches and six Fourier terms give the position
and its first two derivatives. Two arguments model Jupiter–Neptune
perturbations. A third accounts for the annual residual in the observer-relative
training geometry. Three closely spaced arguments describe the motion of the
centre around the Neptune–Triton barycentre as Triton's orbital plane precesses.
The effective spacing is one turn per 685 Julian years. In a separate Horizons
query for Neptune (899) relative to its own system barycentre (8), fitting the
even samples and testing the 1,400 odd samples reduced the maximum three-dimensional
residual from 35.54 km with one frequency to 0.125 km with three.
[Triton's orbit and pole precession](https://academic.oup.com/mnras/article/454/2/2205/2892708).

The least-squares fit constrains the positions and slopes at adjoining patch
edges. Quantization to 10⁻⁸ AU retains both constraints exactly in the integer
coefficients. Neither apparent-position fixtures nor event dates enter the fit.

Beyond the central 400 years a cubic weight joins the new result to the
legacy periodic orbit over one Julian year at either end. Its derivative
contributes to the reported speed. Past 201 Julian years on either side of
J2000 the fallback runs alone and returns the previous coordinates and speeds.
The Neptune-centre Horizons solution ends inside these exterior transitions.
The margin check uses target 8 and reports that different reference explicitly.

## Independent measurements

| Maximum absolute error | Main JS | Previous centre fit | Current |
|---|---:|---:|---:|
| Mean longitude, 123 Horizons epochs | 4.642555″ | 0.008517″ | 0.004193″ |
| Mean latitude on those epochs | 0.358590″ | 0.004029″ | 0.002998″ |
| Range on those epochs | 22,191.64 km | 180.80 km | 98.73 km |
| True longitude on those epochs | 4.773723″ | 0.202507″ | 0.200291″ |
| True latitude on those epochs | 0.489572″ | 0.263613″ | 0.263165″ |
| Station residual, 32 mean/true epochs | 0.011793″/day | 0.011858″/day | 0.011368″/day |
| Ingress-rate residual, 24 brackets | 0.015370″/day | 0.010443″/day | 0.009999″/day |

The independent motion fixture samples 107 TT epochs, including seven
14-day windows to exercise different phases of Triton's motion and nine
observations around the original three interior joins. Continuity tests also
exercise all seven current interior joins. The tests compare the native and
generated JavaScript outputs to fresh apparent LT+S vectors and longitude
rates from independent samples ±0.005 day apart. Sample ceilings are 0.003″
in mean longitude, 0.0021″ in latitude, 50 km in range and 0.00021″/day
in longitude rate. The 12 target-8 checks at the exterior joins and margins
have separate ceilings reflecting the legacy model's accuracy there.

At the slow retrograde ingress near TT 2485583.217121562, the old heliocentric
orbit differed from DE440 by +2.396409″ in mean longitude in the catalog's
IAU 1976/80 convention. DE440 and the Horizons Neptune-system barycentre (8)
agree within 0.12 m at that epoch. The Horizons geocentric vectors for
target 899 and target 8 differ by 2,127 km. Those requests return different
solutions for the target and observer. This difference should not be
ascribed entirely to Triton's motion.

Three fresh Horizons requests separate the remaining timing difference.

| Reference at the 2093 ingress | Crossing JD TT | Rewrite minus reference | Secondary target difference |
|---|---:|---:|---:|
| Apparent LT+S vectors, rotated to the catalog's IAU 1976/80 mean ecliptic | 2485583.2183081820 | +0.956 s | +5.82 minutes |
| Observer quantity 45 (apparent ICRF), rotated to the same catalog mean frame | 2485583.2183165210 | +0.235 s | +1.43 minutes |
| Observer quantity 31, with independent IAU 2000A nutation removed | 2485583.2171372022 | +102.128 s | +10.36 hours |

At the rewrite's root the angular residual is −0.001018″ against the vectors
and −0.108600″ against the observer-derived longitude. The observer-based
event fixture itself is 1.351 symbolic seconds early against the direct
observer request. [Horizons quantity 45](https://ssd.jpl.nasa.gov/horizons/manual.html#45-inertial-apparent-ra--dec) includes the observer-product light corrections but stays in ICRF. Rotated to the catalog mean frame, its crossing is only 0.721 s from the LT+S crossing. Quantity 31 with nutation removed is 101.893 s from quantity 45 in the catalog mean frame. This separates the orientation convention from the much smaller observer-place effect at this epoch. The check does not assign that frame offset to a particular nutation or Earth-orientation parameter. Celestine's public mean frame remains unchanged.

## Reproduction

Run these commands from the repository root. The generator verifies the
digest of its Earth series and the numeric training table. It fetches the
latter once when the local cache is absent. Supply `--earth PATH` for the
[pinned VSOP87E Earth series](https://raw.githubusercontent.com/ctdk/vsop87/faa11898fc4c683e068fc056a9a68c71534e0d42/VSOP87E.ear)
and `--output PATH` to regenerate the coefficients into a separate file.

```sh
uv run --with numpy==2.5.5 ocaml/gen/neptune/fit.py
node scripts/horizons/fetch-fixtures.mjs --rewrite-neptune-motion
npm --prefix ocaml/js run build
uv run --with numpy ocaml/gen/neptune/audit-reflex.py
uv run --with pyerfa --with numpy ocaml/gen/neptune/audit-ingress.py
uv run --with pyerfa --with numpy --with jplephem ocaml/gen/neptune/diagnose-orbit.py
```

The last diagnostic requires the original DE440 kernel at
`.cache/mercury-sextiles/de440.bsp` and verifies its SHA-256. All network and
kernel access is confined to the development tools.
