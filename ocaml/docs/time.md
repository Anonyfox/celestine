# Time scales (module 2)

Spec: [formal/Spec/TimeCalendar.lean](../../formal/Spec/TimeCalendar.lean),
[formal/Spec/Time.lean](../../formal/Spec/Time.lean). Engine: [calendar.ml](../lib/calendar.ml),
[delta_t.ml](../lib/delta_t.ml). Inputs: [earth_rotation.ml](../lib/inputs/earth_rotation.ml),
[usno_delta_t.tsv](../gen/inputs/usno_delta_t.tsv). Root namespace `time` (the package has one entry, `celestine`).

## Physics and derivation

| Piece | Lean | Statement |
|---|---|---|
| Day count, both calendars | `Calendar.noon`, `round_trip`, `reform`, `epoch` | exact integer forward/inverse |
| Julian Date | `Time.jd`, `jd_hour_rollover`, `jd_j2000` | linear in the clock: hours ≥ 24 and zones need no normalisation |
| Floor by reciprocal | `Numerics.floor_div_of_near` | `⌊n·succ(1/d)⌋ = ⌊n/d⌋` for 0 ≤ n < 2^51 |
| Spin kinematics | `Time.secular_deriv`, `accel` | constant ω̇/ω ⇒ ΔT parabola |
| Tidal braking | `ang_mom_kepler`, `ang_mom_deriv`, `tidal_rate`, `solarRatio` | L ∝ n^(−1/3); C ω̇ = −(1+r) L̇ |
| Glacial rebound | `trace_redistribution`, `spin_conservation` | ΔC = ⅔ M R² ΔJ₂; ω̇/ω = −Ċ/C |
| Measured residual | `interp`, `interp_between`, `interp_lipschitz` | linear between USNO knots |
| Beyond the record | `extrap`, `extrap_value`, `extrap_slope`, `extrap_residual_bound` | value and slope continuous at both ends |
| TT → UT1 | `inverse_step`, `inverse_unique`, `inverse_two_steps` | two steps: error ≤ q²·|ΔT|/86400 |

Derived from the inputs: secular LOD growth 2.065 ms/cy (tides 2.535, rebound −0.470), ΔT curvature
37.705 s/cy². The long-term value observed historically is about 32.5 s/cy² (quoted from memory,
not checked against the source). The gap most likely comes from the stated equal-lag assumption for
the solar tide. It is reported, not tuned. Inside the record, the measured residual absorbs it.

Inputs that are measurements of something no equation here produces ([sources](../gen/inputs/README.md)):
- Stephenson, Morrison & Hohenkerk 2016, Table S15, sampled annually from 1000.0. This is a spline
  through timed eclipse observations (CC BY 4.0).
- The USNO record from 1660.5, the first USNO epoch agreeing with SMH within target.

`ocaml/gen/decimate.ml` thins the 1,932 combined points to 106 knots with precision targets of 1.0 s
(before 1800, where the records are published in whole seconds), 0.6 s (1800–1899), 0.15 s
(1900–1954) and 0.05 s (from 1955). Those are about half of main's measured maximum error per era.
The two records disagree by 1.2–5.2 s over 1657–1660, and SMH is used there.
`residual_relaxation` (30 years) is a stated assumption.

## Tricks

- Clock linear in the Julian Date: no hour/day normalisation branches (main normalises).
- Reciprocals rounded up instead of divisions in the inverse, plus Meeus's 30.6001 month factor (12
  cases checked exhaustively), and `/4` written as an exact `*0.25`.
- TT → UT1 in two proven contraction steps (main uses three).

## Exam (native and JS)

- Calendar: all 730,845 days from 1000-01-01 to 3000-12-31 exact against a day-by-day oracle, in
  both directions; hour 84, time zones and J2000 checked for the consumer contract.
- ΔT: all 1,271 USNO points from 1660.5 and all 661 annual SMH values from 1000 to 1660 within
  their target (worst = 1.000 × target, by construction).
- TT → UT1 → TT residual ≤ 4.7e-10 days (1 ulp) over 1000–3000.
- Hold-out (record cut at 2000.0): predicting 2000–2026.7 is off by at most 16.0 s.

| Year | ΔT (s) |
|---|---:|
| 1000 | 1467.5 |
| 1400 | 474.3 |
| 1600 | 89.4 |
| 1800 | 12.1 |
| 1900 | −2.7 |
| 2000 | 63.8 |
| 2050 | 84.7 |
| 2100 | 165.0 |
| 3000 | 5115.5 |

**Next exam (module 6):** the same supplement's Tables S01–S14 hold the original timed eclipse
observations (Babylonian, Chinese, Greek, Arab). Once the engine has its own Moon, predicting those
timings tests ΔT before 1657 independently of the spline.

## Measured (`npm run rewrite:check`, arm64 macOS, Node 24, 2026-12-12)

| Workload | main ns/call | rewrite ns/call | ratio |
|---|---:|---:|---:|
| toJulianDate | 4.4 | 3.5 | 0.786 |
| fromJulianDate | 13.7 | 11.0 | 0.798 |
| deltaTAt 1000–3000 | 20.5 | 11.3 | 0.554 |
| deltaTAt 1657–2026 | 13.3 | 10.0 | 0.752 |
| toTT | 21.4 | 11.3 | 0.531 |
| toUT | 67.4 | 27.7 | 0.419 |

Size: the whole `time` bundle is 3,666 B min / 2,029 B gzip-9. Main's same surface is
2,570 / 1,334 (1.52×). The growth comes from the measured record (106 knots covering 1000–2026 at
tighter targets, against main's 47 knots from 1800 plus fitted polynomials) and from the ΔT physics.

Not yet ported from main's `time` namespace: sidereal time (module 4), plus `isLeapYear`,
`daysInMonth`, validation, formatting and constants (compatibility layer, module 13).
