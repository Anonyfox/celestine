# Time scales (module 2)

Spec: [formal/Spec/TimeCalendar.lean](../../formal/Spec/TimeCalendar.lean),
[formal/Spec/Time.lean](../../formal/Spec/Time.lean). Engine: [calendar.ml](../lib/calendar.ml),
[delta_t.ml](../lib/delta_t.ml). Inputs: [earth_rotation.ml](../lib/inputs/earth_rotation.ml),
[usno_delta_t.tsv](../gen/inputs/usno_delta_t.tsv). Public subpath: `celestine/time`.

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

Inputs that are measurements of something no equation here produces: the USNO ΔT record 1657–2026
(1,278 rows), thinned by `ocaml/gen/decimate.ml` to 86 knots with precision targets of 1.0 s
(before 1800, where the record is published in whole seconds), 0.6 s (1800–1899), 0.15 s
(1900–1954) and 0.05 s (from 1955). Those are about half of main's measured maximum error per era.
`residual_relaxation` (30 years) is a stated assumption.

## Tricks

- Clock linear in the Julian Date: no hour/day normalisation branches (main normalises).
- Reciprocals rounded up instead of divisions in the inverse, plus Meeus's 30.6001 month factor (12
  cases checked exhaustively), and `/4` written as an exact `*0.25`.
- TT → UT1 in two proven contraction steps (main uses three).

## Exam (native and JS)

- Calendar: all 730,845 days from 1000-01-01 to 3000-12-31 exact against a day-by-day oracle, in
  both directions; hour 84, time zones and J2000 checked for the consumer contract.
- ΔT: all 1,278 USNO points within their target (worst = 1.000 × target, by construction).
- TT → UT1 → TT residual ≤ 4.7e-10 days (1 ulp) over 1000–3000.
- Hold-out (record cut at 2000.0): predicting 2000–2026.7 is off by at most 16.0 s.

| Year | ΔT (s) |
|---|---:|
| 1000 | 2495.4 |
| 1400 | 625.3 |
| 1600 | 140.3 |
| 1800 | 12.1 |
| 1900 | −2.7 |
| 2000 | 63.8 |
| 2050 | 84.7 |
| 2100 | 165.0 |
| 3000 | 5115.5 |

**Known regression:** before 1657 there is no measured record, so ΔT is physics plus relaxation.
At 1000 CE that gives about 2,495 s, against about 1,570 s in the published eclipse-based
reductions, which main follows. Fixing it needs the measured pre-1657 record as an input
(Stephenson, Morrison & Hohenkerk 2016 / 2020 addendum). The publisher and the HM Nautical Almanac
Office server both refuse automated downloads.

## Measured (`npm run rewrite:check`, arm64 macOS, Node 24, 2026-12-12)

| Workload | main ns/call | rewrite ns/call | ratio |
|---|---:|---:|---:|
| toJulianDate | 7.2 | 6.2 | 0.867 |
| fromJulianDate | 12.9 | 10.3 | 0.798 |
| deltaTAt 1000–3000 | 20.2 | 11.6 | 0.571 |
| deltaTAt 1657–2026 | 12.3 | 8.8 | 0.709 |
| toTT | 20.2 | 11.5 | 0.570 |
| toUT | 70.6 | 31.4 | 0.434 |

Size: the whole `celestine/time` bundle is 3,339 B min / 1,855 B gzip-9. Main's same surface is
2,570 / 1,334 (1.38×). The growth comes from the record covering 1657–1800 at tighter targets and
from the ΔT physics.

Not yet ported from main's `time` namespace: sidereal time (module 4), plus `isLeapYear`,
`daysInMonth`, validation, formatting and constants (compatibility layer, module 13).
