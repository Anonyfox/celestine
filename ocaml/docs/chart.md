# Chart, transits, progressions (module 12)

Specs: [Chart.lean](../../formal/Spec/Chart.lean), [Transits.lean](../../formal/Spec/Transits.lean),
[Progressions.lean](../../formal/Spec/Progressions.lean). Engines: [chart.ml](../lib/chart.ml),
[transits.ml](../lib/transits.ml), [progressions.ml](../lib/progressions.ml). Bindings:
[chart.mjs](../js/src/chart.mjs), [transits.mjs](../js/src/transits.mjs),
[progressions.mjs](../js/src/progressions.mjs). Root namespaces (the package has one entry, `celestine`): `chart`,
`transits` (which also holds main's `celestine/retrograde`) and `progressions`.

This module is composition. Every number comes from an examined module:

| Source | Modules |
|---|---|
| Time, ΔT | 2 |
| Frames, sidereal time | 4 |
| Positions | 5–7 |
| Houses | 9 |
| Aspects | 10 |
| Certified searches | 11 |

What this module adds is stated and proven below.

## Chart

`calculateChart(birth, options)` takes civil time, either hours east of UT or an IANA zone. A local time skipped by a transition throws; a repeated one resolves to its first occurrence. It applies module 2's ΔT, unless `deltaT` overrides it.

`calculateChartAt(jd, place, options)` takes TT. Positions of all requested bodies come from one call, which shares the frame of date and Earth's state. Sidereal time and obliquity are taken at the same instant. There is one frame for everything: mean equinox, or true equinox with `includeNutation` (apparent sidereal time, true obliquity).

| Piece | Lean | Statement |
|---|---|---|
| Sect | `zenith_unit`, `ecliptic_altitude_sine` | day ⇔ the Sun's centre above the horizon, z·s > 0 with the zenith in the ecliptic frame. For ecliptic points z·s = c·sin(λ − ASC), so this is "Sun in houses 7–12" for β = 0. It also holds inside the polar circles. |
| Lots | `fortune_spirit_reflect`, `lot_night_reflect` | Fortune = A + ☾ − ☉ by day, A + ☉ − ☾ by night; Spirit is the reverse. They mirror each other in the ascendant. |
| House of a point | `fwd`, `house_unique` | half-open forward arc [cᵢ, cᵢ₊₁), exactly one house |

Behaviour:

- Placidus and Koch become Porphyry inside the polar circles (|φ| ≥ 90° − ε), and `houses.system` and `warnings` say so. Main had three disagreeing limits (66.0°, 66.5° and ≈ 66.56°) and dropped its warnings.
- Small bodies of the default set outside their modelled span (1800–2200 CE) are left out with a warning.
- Aspects run between the planets, the points (without the south nodes, which repeat the north nodes') and the ascendant and midheaven.
- The summary counts the planets, as main's does.

Output: `jd`, `jdUT`, `deltaT`, `siderealTime`, `obliquity`, `isDaytime`, `planets`, `points`, `lots`, `angles`, `houses`, `aspects`, `patterns`, `summary`, `warnings`. Every placement carries `signName`, `degree`, `minute`, `second` and `formatted`.

## Transits

Every question is about d(t) = λ(t) − L for fixed natal longitudes:

| Piece | Lean | Statement |
|---|---|---|
| Exact hit, in orb | (definitions) | d = ±φ; \|fold d − φ\| ≤ o |
| One sweep | `Spec.Search.safe_step` | every level of every natal point, aspect, orientation and orb edge goes into one sorted target list. The certified crossings kernel (module 11) is complete for all of them at once. |
| Passes from events | `band_after_crossing_up`, `band_after_crossing_down` | membership in an orb band changes only at its edges, and the direction says which side follows. Passes are assembled from the ordered events plus one position at the window's start. |
| Applying | `Spec.Aspects.applying_iff` | the deviation's rate is negative, with the natal point at rest |
| Shadow | `Shadow` | from the last time at the direct station's longitude before the retrograde station to the first return to the retrograde station's longitude |

API:

- `getTransits` takes a snapshot: the closest aspect per pair, with strength and phase.
- `searchTransits` returns orb passes with all exact hits and clipping.
- `findHouseIngresses` reads the natal cusps or a chart.
- `findRetrogradePeriods` returns periods with stations and shadow. `getRetrogradeProgress` gives the phase and the fraction done.
- `findNextTransit` returns the next exact hit, searched.
- `chartToNatalPoints` and `transitOrb` are main's orb rule: the base orb, +1 for a transiting Sun or Moon, +1 for a natal luminary, +1 for an angle, +0.5 for the slow bodies. The rule can be replaced by a number or a function.

## Progressions

| Piece | Lean | Statement |
|---|---|---|
| Time map | `prog`, `progressed_strictMono`, `progressed_inverse`, `progressed_deriv` | p(t) = b + (t − b)/k is affine and increasing. An event of the progressed sky at q happens at t = b + k(q − b), in the same direction, with the rate divided by k. |
| Rates | (derived) | secondary k = Y, tertiary k = M, minor k = Y/M. Y = 360°/L̇☉ and M = 360°/L̇☾ come from module 4's arguments (L☉ = F + Ω − D, L☾ = F + Ω): Y = 365.242192 d, M = 27.321582 d. |
| Arc | `arc_lift` | λ(p) − λ(b) lifted: the signed difference + 360° × the net crossings of the natal place's opposite point. This is exact for the progressed Moon's whole turns; main estimated them from a mean motion. |
| Solar arc | `solar_arc_level` | a directed x meets natal L at φ ⇔ λ☉(p) = λ☉(b) + L + φ − x. Every directed aspect and ingress is a crossing of the progressed Sun. |

API:

- `calculateProgression(natalChart, jd, options)` returns a state.
  - Types: `secondary`, `tertiary`, `minor` and `solar-arc`.
  - Angles: `solar-arc` in longitude, `solar-arc-ra` in right ascension, or `naibod` (RAMC + the Sun's mean motion per progressed day).
  - It also returns the progressed lunation phase and the aspects to the natal chart.
- `findProgressionEvents(natalChart, startJD, endJD, options)` returns events, each a certified module 11/12 event of the progressed sky mapped back to the date of life:
  - sign ingresses;
  - stations;
  - lunation phases (every 45°);
  - aspect passes to the natal chart;
  - for solar arc, directed aspects and ingresses.

## Tricks

- **One sweep per body for any number of natal points and aspects:** the kernel takes the next target above and below by binary search, so the levels cost a log factor, not a loop. A year of transits for 9 bodies × 19 natal points × 5 aspects takes 0.11 s; main's `searchTransitPasses` takes 6.2 s.
- **Passes without re-evaluation:** band membership follows from crossing directions (`band_after_crossing_*`).
- **Directions on one body:** every directed pair is a synthetic natal point of the progressed Sun.
- **Kernel fix found here (module 11 kernel, `search.ml`):** with levels a few ulps apart (2.8e-14°), a certified step could be shorter than the spacing of binary64 Julian Dates, so t stopped advancing. Every step now takes the kernel's documented forced minimum `tol`; levels passed inside it are still found by the sign-change pass. All exams are unchanged.

## Exam

**Charts vs JPL Horizons** (`ocaml/test/chart`, 40 seeded charts 1800–2024, ±65° latitude, whole chain from UT):

- Body rows are frame-corrected; arcseconds.
- Main has its minute-rounded input moved exactly. Its bodies are at our TT, which flatters main.

| Quantity | 1900–2024 | 1800–1899 | main 1900–2024 | main 1800–1899 |
|---|---:|---:|---:|---:|
| Sun | 0.184 | 0.425 | 0.463 | 0.975 |
| Moon | 3.214 | 7.486 | 7.302 | 11.927 |
| Mercury | 0.260 | 0.527 | 0.846 | 1.494 |
| Venus | 0.265 | 0.468 | 0.610 | 0.986 |
| Mars | 0.525 | 0.352 | 0.845 | 0.737 |
| Jupiter | 1.063 | 0.586 | 1.528 | 1.181 |
| Saturn | 0.470 | 0.396 | 1.840 | 2.208 |
| Uranus | 1.106 | 1.088 | 2.282 | 0.508 |
| Neptune | 1.087 | 1.081 | 1.622 | 2.953 |
| Pluto | 1.055 | 0.324 | 0.819 | 1957.138 |

Two rows go to main by less than our module 5 accuracy (Uranus 1800–1899, Pluto 1900–2024). Those are checked against that accuracy (1.314″ and 1.156″).

Sidereal time against Horizons:

| UT reading | Ours | IAU 2006 formula | Main |
|---|---:|---:|---:|
| UT = UT1, before 1962 | 0.860″ | 0.742″ | 0.425″ |
| UT = UTC, 1962 onwards (includes DUT1) | 9.818″ | 9.897″ | 9.914″ |

- Before 1962 Horizons and main both use the IAU 1982 GMST, so this row reflects a convention.
- Ours stays within 0.129″ of the IAU 2006 formula, which is inside module 4's bound.
- After 1962 the row includes DUT1, which no model predicts.

Sect matches the ecliptic rule on 20 000 random charts below 60° latitude. Lots and house membership are exact.

**Transits** (`ocaml/test/transits`): shadows vs Horizons.

- Main's fixture is used; arcseconds implied by |Δt|·|λ̇|, frame-corrected.
- Main's limits are its measured maxima rounded up.

| Body | Ours | Main |
|---|---:|---:|
| Mercury | 0.091 | 0.80 |
| Venus | 0.182 | 0.80 |
| Mars | 0.122 | 0.60 |
| Jupiter | 0.141 | 0.40 |
| Saturn | 0.296 | 0.20 |
| Uranus | 0.686 | 0.40 |
| Neptune | 0.370 | 0.25 |
| Pluto | 0.110 | 0.20 |
| Station longitudes | 0.784 | 3.3 |

- The Saturn, Uranus and Neptune rows lie within module 5's accuracy over 2000–2100. There ours beats main: 0.446/1.176/1.164″ against 1.242/2.424/2.676″.
- Orb passes from one sweep match module 11's per-pair search for 14 998 passes, within 6.1e-7 days.
- House ingresses: 593 events, at most 4.8e-7 days off the cusp, none missed by a dense scan.
- Applying matches a central difference in 4288 of 4288 cases.
- The next exact hit agrees with module 11 within 1.5e-8 days.

**Progressions** (`ocaml/test/progressions`):

| Check | Result |
|---|---|
| Tropical year vs IERS 2010 (Simon et al.) | 365.242192 d against 365.242190 d |
| Tropical month vs IERS 2010 | 27.3215822 d against 27.3215822 d |
| Progressed ingresses, aspect hits, lunations | at most 5.7e-7 progressed days off their levels at p(t) |
| Stations | the rate changes sign around p(t) in every case |
| Lifted arc vs dense unwrapping | 1.8e-11° |
| Directed hits and ingresses | at most 1.9e-7° |

Main's progression tests have no external oracle. Its progressed angles were wrong for every chart: the JD was passed as sidereal time.

## Cost (JS, cold per call, ratio vs 0.9.0, measured during the rewrite)

| Workload | main µs | ours µs | ratio |
|---|---:|---:|---:|
| `calculateChart`, defaults | 144.4 | 58.0 | 0.40 |
| `calculateChart`, Koch, true equinox | 127.3 | 65.8 | 0.52 |
| `calculateTransits` / `getTransits` (9 × 12) | 78.9 | 31.7 | 0.40 |
| `searchTransitPasses` / `searchTransits` (3 bodies × 12 points, 60 d) | 49 591 | 5 344 | 0.11 |
| `calculateAllIngresses` / `findHouseIngresses` (Mars, 1 y) | 1 939 | 208 | 0.11 |
| `findRetrogradePeriods` + shadows (Mercury, 1 y) | 2 521 | 644 | 0.26 |
| `getRetrogradeProgress` (Mars) | 2 982 | 401 | 0.13 |
| `calculateProgression`, natal chart included | 504.8 | 242.4 | 0.48 |

## Size (gzip-9, whole subpaths vs main)

| Subpath | main | ours | ratio |
|---|---:|---:|---:|
| `chart` | 35 699 | 55 823 | 1.56 |
| `transits` (main: `transits` + `retrograde`) | 31 470 | 50 221 | 1.60 |
| `progressions` | 29 007 | 57 080 | 1.97 |

Each bundle carries the ephemeris (positions are what these subpaths compute with); within the
2× per subpath accepted for accuracy and speed.
