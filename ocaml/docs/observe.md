# Observation: topocentric places, phase, separation, disks, horizons

Spec: [formal/Spec/Observe.lean](../../formal/Spec/Observe.lean). Engine:
[observe.ml](../lib/observe.ml). Inputs: [inputs/observation.ml](../lib/inputs/observation.ml)
(WGS84, IERS Earth rotation rate, IAU au and nominal radii). JS: `celestine/ephemeris`
(`observe`, `getPhase`, `getAngularSeparation`, `getDiskRadius`, `horizonAltitude`); the Moon's
named phases are `celestine/events` `getMoonPhase` ([events](events.md)).

## Model

| Step | Formula | Lean |
|---|---|---|
| Time | input TT (as everywhere in the library); bodies at TT, the Earth's rotation at UT1 = TT − ΔT (module 2) | — |
| Equatorial | apparent ecliptic of date → equator by the true obliquity ε_A + Δε | — |
| Sidereal angle | θ = GMST (module 4) + Δψ cos ε_A + λ | — |
| Observer | WGS84 point at (φ, λ, h), rotated by θ; velocity ω × o | — |
| Topocentric | d = g − o (parallax), + \|d\| v_obs/c (diurnal aberration) | — |
| Horizontal | altitude asin(d̂·up), azimuth atan2(d·east, d·north) in the geodetic east–north–up basis | `local_basis`, `zenith_unit`, `altitude_formula` |
| Separation | atan2(\|u × v\|, u·v), full precision at every angle | `lagrange` |
| Phase | i = angle at the body between the Sun and the observer; k = (1 + cos i)/2 | `illuminated_bounds` |
| Disk | semidiameter asin(R/d), IAU nominal radii | — |
| Horizons | rise/set: −(34′ + semidiameter) for the upper limb; twilights −6°, −12°, −18° of the Sun's centre | — |

Nutation (Δψ, Δε) is module 4's series, carried in the ephemeris data and evaluated by the
ephemeris series evaluator. Module 4's unrolled nutation code stays out of the
`celestine/ephemeris` bundle. Polar motion (≤ 0.3″ on the zenith) is not modelled.

## Exam (ocaml/test/observe)

The fixture is JPL Horizons observer tables for the Greenwich meridian (0° E, 51.4769° N, 46 m)
at 60 TT instants 1900–2100 (fixture `observer_tables.json`). Each instant uses Horizons' own
local apparent sidereal time, which separates the geometry from time-scale conventions. Horizons
takes UT as UTC after 1962 (up to 0.9 s, about 13″ of rotation, from UT1) and extrapolates ΔT
differently, by up to about 85 s by 2100. ΔT itself is module 2's exam, sidereal time module 4's.

| Body | RA·cos δ | Dec | Az·cos h | Alt | phase angle | illuminated | diameter |
|---|---:|---:|---:|---:|---:|---:|---:|
| Sun | 0.42″ | 0.08″ | 0.39″ | 0.31″ | — | — | 0.001″ |
| Moon | 2.41″ | 0.99″ | 2.24″ | 1.63″ | 0.003° | 0.004% | 0.23″ |
| Mars | 1.06″ | 0.30″ | 0.75″ | 0.92″ | 0.003° | 0.003% | 0.000″ |
| Jupiter | 0.87″ | 0.31″ | 0.90″ | 0.54″ | 0.006° | 0.000% | 0.000″ |

The errors are at each body's geocentric accuracy (module 5–6 exams): the observation geometry
adds nothing measurable. With Horizons' UT input where it means UT1 (before 1962), the full
pipeline from UT1 agrees within 0.6″ in azimuth and altitude (Jupiter).

## Cost

- **Size.** The layer adds about 3.6 KB gzip to `celestine/ephemeris`: its code plus the ΔT record
  for UT → TT. The whole entry is 1.76× main. The gate's "shared surface" row compares only main's
  exports and so reads about 2.05×; main has no observation layer to count.
- **Speed.** About one apparent position plus one nutation evaluation per call.
