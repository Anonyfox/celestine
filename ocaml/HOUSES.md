# Houses in the rewrite

The timings and sizes below record the module port. The [cross-module audit](OWNERSHIP.md) gives the later measurements after sharing calculations across callers.

`Celestine.Houses` and `celestine/houses` implement Equal, Whole Sign, Porphyry,
Placidus, Koch, Regiomontanus and Campanus. Coordinates are degrees north and
east. The civil entry point takes a UT Julian date for sidereal rotation and
converts the instant to TT for mean obliquity. The low-level entry point takes
the local mean sidereal angle (ARMC) and obliquity directly in degrees.

```ts
import { julianDate, toTT } from 'celestine/time';
import { calculateHouses, getHousePosition } from 'celestine/houses';
import { getBodyHouse } from 'celestine/chart';

const ut = julianDate(2000, 1, 1, 12);
const natal = calculateHouses(ut, { latitude: 51.5, longitude: 0 }, 'placidus');
const house = getHousePosition(natal, 10); // ecliptic longitude in degrees
const transitingMarsHouse = getBodyHouse(natal, 'Mars', toTT(julianDate(2026, 12, 10)));
```

Chart snapshots include the selected division and a house number on each
placement. Transit placement uses the supplied cusps; computing a new sky
position does not move the natal houses. `houseChange` compares two sampled
positions and returns the endpoint house numbers when they differ. It does
not search for intermediate crossings. In OCaml, `Houses.at_ut` prepares
a reusable frame, `Houses.divide` selects one system, `Houses.all` returns
all seven, and `Houses.house_of` assigns a longitude.

## Polar geometry

- At or beyond either date-dependent polar circle (absolute latitude ≥ 90°
  minus obliquity), a Placidus or Koch request returns Porphyry. The result
  exposes both `requested` and `system`. No logging or state change occurs.
- For a reversed polar quadrant, the table uses the Swiss house convention.
  Campanus and Regiomontanus can run in decreasing longitude; their returned
  meridian axis then points to cusp 10. Division angles follow that convention.
  Standalone `houseAngles` continues to return the geometric axes.
- At an exact geographic pole or a coincident ecliptic and horizon the frame
  is undefined and the calculation rejects it.
- A cusp belongs to the house it starts, including at the Aries wrap.
  Membership uses binary search in circular order, comparing the original
  longitudes directly so adjacent floating-point values remain distinguishable.

## Verification

The 840 cusp references cover all twelve cusps of seven systems at ten
sidereal-angle/latitude pairs. They are computed independently by
`pyswisseph==2.10.3.2` with `houses_armc`, i.e. exactly the supplied frame.
At unsupported latitudes the generator explicitly requests Porphyry. Swiss
Ephemeris is used only to generate development references. Reproduce the new
fixture with `uv run --python 3.11 --with pyswisseph==2.10.3.2 python ocaml/test/houses/references.py`.
The original ERFA angle fixtures are unchanged.

Maximum sampled difference below the polar circle was 0.00135″ for the rewrite
and under 0.000001″ for main. The largest difference comes from Placidus,
where the rewrite solves the semi-arc equation directly with bracketed Newton
iteration. A native test checks the defining equation at 7,200 cusps, including
both polar circles approached from within. At polar latitudes main differed
by up to 180° and the rewrite by less than 0.000001″ on this grid.
These figures describe agreement with the stated conventions at sampled points.

Two additional reference grids exercise geometries that Swiss agreement alone
does not settle. The generator works at 90 decimal digits and consumes the exact
binary64 inputs. For 18 near-coincident horizon/ecliptic plane intersections,
the previous rewrite rejected four valid frames and missed by up to 3.226° on
the others. Both targets now resolve all 18 within 1e-11°. For 960 Placidus cusps
at 240 frames, bisection of the original semi-arc equation agrees with both
targets within 1e-12°. The nearest latitude is one representable step inside
the polar circle. These are angular errors, in degrees. Regenerate with
`uv run --with mpmath==1.3.0 python ocaml/test/houses/polar_reference.py`.

### Why Placidus differs from the Swiss grid

The largest discrepancy occurs at cusp 3 with ARMC 245°, latitude
66.55070888888899° N and obliquity 23.439291111111°. The site is 0.01°
inside the polar circle, so both implementations return Placidus.

| Method | Cusp 3 longitude | Absolute error against the transit-time calculation |
| --- | ---: | ---: |
| 90-decimal transit-time calculation | 54.83674246934522144269° | Reference |
| Rewrite, native OCaml and generated JS | 54.836742469345204° | 6.40 × 10⁻¹¹″ |
| Swiss 2.10.03 direct call | 54.836742843933514° | 0.001348518″ |
| Swiss fixture, rounded to ten decimals | 54.8367428439° | 0.001348397″ |
| Local Swiss build with tighter stopping threshold | 54.83674246934522° | < 2 × 10⁻¹¹″ |

The independent [reference generator](test/houses/placidus_transit_reference.py)
bisects ecliptic longitude. For each trial point it derives rise and transit
times from equatorial coordinates and checks the required third of the
diurnal or nocturnal arc. It uses neither the production half-angle solver nor
Swiss code. Regenerate with `uv run --with mpmath==1.3.0 python ocaml/test/houses/placidus_transit_reference.py`.
Both targets agree with its binary64 references within 3.1 × 10⁻¹⁰″ over the
40 intermediate and opposite cusps in the five nonpolar Placidus frames.

[Swiss 2.10.03](https://github.com/aloistr/swisseph/blob/v2.10.03/swehouse.c#L1920-L1945)
stops when successive cusp estimates differ by less than 0.01″. We built the
C sources shipped in pyswisseph 2.10.3.2 twice with the same compiler options
and called `swe_houses_armc` on those inputs. Changing only
`VERY_SMALL_PLAC_ITER` from `1.0 / 360000.0` to `1e-13` degrees produced
the last row. Main JS returned 54.83674284393351°. The unmodified Swiss grid
remains a compatibility check alongside the independent mathematical reference.

The polar regression grids still measured at most 5.63 × 10⁻¹⁰″ on 960
near-grazing intermediate cusps and 1.03 × 10⁻¹⁰″ on 18 polar ascendants.
The production code was unchanged. On the existing Placidus benchmark the
fresh main / rewrite / native medians were 2.017 / 0.332 / 0.319 µs on
Node 20.20.2 and 1.915 / 0.313 / 0.315 µs on Node 24.14.1 (arm64 macOS).

## Implementation

Placidus uses one safeguarded Newton solver on both targets. Expressing the
unknown as the tangent of a half-angle lets each iteration rotate with scalar
arithmetic. Near grazing, subtracting two sines close to one loses the residual.
The solver switches to the equivalent expression in their cosines and the
angular distance to the polar circle. Each accepted Newton step stays inside
the bracket, and bisection finishes if Newton stalls. The generated JS loop
uses scalar locals with no per-iteration arrays. Campanus and Regiomontanus
now share a projection of their house planes. The public APIs are unchanged.

## Timings

Apple M5, macOS arm64, native OCaml 5.4.1 and main commit `c71bcc7e9572`.
Medians in microseconds per workload across twelve balanced rounds after warmup.
The 32 sites and dates alternate through a fixed sequence. Single and all-system
times include conversion from UT and consumption of every returned cusp. Lookup
uses the actual longitudes of all 21 bodies and precomputed Placidus cusps;
ephemeris and cusp construction are outside that timer. Native runs inside a
persistent process; no IPC is timed.

| Workload | Main Node 20 | Rewrite Node 20 | Native | Main Node 24 | Rewrite Node 24 | Native |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| One Placidus chart of cusps | 2.754 | 0.466 | 0.408 | 3.237 | 0.461 | 0.523 |
| All seven systems | 5.918 | 1.993 | 0.875 | 5.880 | 1.721 | 0.994 |
| 21 placements | 4.343 | 0.285 | 0.268 | 2.789 | 0.205 | 0.222 |

In a separate 16-round interleaved comparison against saved artifacts of the
preceding rewrite, Node 20/24 Placidus time fell by 50%/52%, all seven systems
by 50%/44%, and 21 placements by 11%/12%. In the same two runs native Placidus
time fell by 58%/58%. Comparing matched pairs matters because CPU speed varied
between benchmark runs. No timing is a cross-machine guarantee.

## Consumer cost

Neutral-platform ESM consumer bundles, in minified/gzip-9 bytes:

| Import | Main | Rewrite |
| --- | ---: | ---: |
| Complete Houses namespace | 9,171 / 3,616 | 7,878 / 3,450 |
| calculateHouses | 5,958 / 2,391 | 7,068 / 3,142 |
| getHousePosition | 302 / 238 | 1,020 / 591 |

The namespaces have different export surfaces. The rewrite's civil-time entry
includes UT-to-TT and sidereal rotation; main's function accepts sidereal time
and Julian centuries from its caller. The isolated lookup supports decreasing
rings. No planetary coefficient tables are required for Houses.

Reproduce with `npm run build`, `npm --prefix ocaml/js test`,
`node ocaml/js/size-houses.mjs --main`, and `node ocaml/js/compare-houses.mjs`.
Run `node ocaml/js/bench-houses.mjs` with each desired Node executable.
