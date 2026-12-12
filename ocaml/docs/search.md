# Event search (module 11, ephemeris-independent layer)

Spec: [formal/Spec/Search.lean](../../formal/Spec/Search.lean). Engine: [search.ml](../lib/search.ml).
Internal JS entry `search` (tests and bench only; the public `celestine/events` comes with the
ephemeris). Inputs: none.

Every event is a time at which a function of time given by the caller does something: an
unwrapped longitude reaches `α + 360k` (ingress, aspect, phase, season), or a speed changes sign
(station). The kernels take the function as a closure `f t s` that writes `s.value` and `s.rate`,
and are told their assumptions explicitly. Those assumptions are the whole contract.

## Kernels → Lean

| Kernel | Assumption the runtime relies on | Guarantee | Lean |
|---|---|---|---|
| `crossings` | `\|f''\| ≤ M` and `\|rate − f'\| ≤ er` on `[t0, t1]` | no crossing of any level is skipped; every one reported within `tol` | `taylor_upper`, `taylor_lower`, `reach_eq`, `below_reach`, `safe_up`, `safe_down`, `safe_step`, `certify`, `window_mid`, `lift` |
| `extrema` (stations) | sign changes of the rate more than `step` apart | each sign change found once, with its kind; none spurious | `Separated`, `one_zero`, `same_sign`, `sign_change`, `station_kind` |
| `roots` | zeros of the value more than `step` apart | same, for the value | as above |
| bracket refinement | none beyond a sign change | width `≤ 2 tol` in at most `5 ⌈log₂(w₀ / 2tol)⌉` evaluations | `bracket_root`, `group_halving`, `halvings_enough` |
| timing | the caller's value error `ε`, `\|f'\| ≥ m` | the time moves by at most `ε/m` | `time_from_residual`, `timing_error` |
| value-only screen | surrogate within `E`, `\|f''\| ≤ M` | the chord band `E + M(b−a)²/8` encloses every hit | `chord_lower`, `crossing_at`, `first_lift`, `skip_interval` |

**Safe step.** From one sample (value `v`, rate `r`), the parabolas
`v + (r ± er)h ± M h²/2` enclose `f(t + h)`. The step to the first time the upper one reaches the
next level above (`reach g (r+er) M`) or the lower one the next level below
(`reach g (−(r−er)) M`) cannot cross a level. `reach g s M = (−s + √(s² + 2Mg))/M`, evaluated as
`2g/(s + √…)` for `s ≥ 0` (`reach_stable`). One evaluation per step, and no assumption on the number
of extrema in a step. Near a level the gap shrinks quadratically, like Newton's method that never
overshoots.

**Certified crossing.** When the lower parabola also reaches the level (`r − er > 0`,
`2Mg ≤ (r − er)²`), the crossing is unique and lies in `[t + reach, t + enter]`, where
`enter g r M = 2g/(r + √(r² − 2Mg))`. The function then stays past the level until
`t + leave = t + (r + √…)/M` (`certify`). The window is about `M g²/r³ + 2 er g/r²` wide. Once it is
below `2 tol` the midpoint is reported with no further evaluation, and the next step starts from
the same sample.

**Convention.** A value exactly on a level counts as at-or-above it. A step from `v0` to `v'`
crosses exactly the levels in `(min, max]`. A start exactly on a level moving up is an event at
`t0`. A tangency is therefore never a single event; floating-point noise at an exact tangency can
give an up/down pair at one instant.

**Lifting.** A longitude reduced to `[0, 360)` is lifted as `c + signedDeg(x − c)` from the linear
prediction `c = v + r h`. This is exact while `er h + M h²/2 < 180°` (`lift`, `prediction`). The
step is capped at 90°.

**Brackets.** A sign change between samples, after a forced step or rounding in `crossings`, and
always in `roots`/`extrema`, is refined in groups of five evaluations. The first four are free
trials, and the fifth is a bisection unless the trials already halved the bracket
(`group_halving` with H = 4). Free trials:

- Newton from the last point, for value roots and crossings.
- The root of the derivative of the cubic Hermite interpolant of the value through the two
  evaluations with the smallest |rate|, for stations. The rates are the slopes, and the value
  difference carries the integral of the rate. Once that difference is rounding noise, the secant
  of the rates is used instead.
- False position on the bracket, when the prediction is unusable (a flat or noisy rate).
- A trial within `tol` of a bracket end moves `tol` inside it. This closes the bracket when the
  prediction holds.

## What the caller must supply

- `crossings`: a bound `M` on `|f''|` over the window, and `er` for an approximate rate. For a
  geocentric longitude, `λ = atan2(y, x)` of the ecliptic projection gives
  `λ'' = (xÿ − yẍ)/ρ² − 2λ'ρ'/ρ`, so `|λ''| ≤ |a|/ρ + v²/ρ²`. Here ρ, v and a are the projected
  geocentric distance, speed and acceleration. Mercury: ρ ≥ 0.5 AU, v ≤ 0.052 AU/d and
  |a| ≤ 3.44e-3 AU/d² give 1.0°/d², and 1.1 is used. The Sun, from the Kepler term `2en²` plus the
  Earth–Moon wobble, is 1e-3°/d². Deriving these per body from module 3's dynamics is the events
  API's job.
- `extrema`: a step below the smallest separation of sign changes of the rate. For Mercury's
  stations the tests use 18 d, below the 19.8 d minimum over 1900–2100 from main's audit.
- Times are reported within `tol` of the event of the closure taken as exact. Rounding in the
  closure blurs an event by its noise over the local slope. Main's Mercury rate, a ±0.001 d
  difference, flickers in sign over bands up to 2.5 ms wide at slow stations.

## Measurements

Native tests (`ocaml/test/search`) cover a cubic with levels at a near-tangency (two crossings
1.15e-3 apart), an exact tangency, and its extrema and roots. They also cover events at `t0` and
`t1` and on sample points, upward and downward wraps through 360°, a body hovering around 0°, and
40 random sums of sines over 400 d with retrograde loops, 12 cusps and half of them with an inexact
rate. The results:

- 745 crossings: all found, none spurious, at most 6.3e-10 from the oracle (tol 1e-9), 6.6
  evaluations per crossing in total.
- 579 stations: 4.31 refinement evaluations each, at most 5.
- 509 single-station brackets 0.37–12.9 wide: 4.15 refinement evaluations on average, at most 6.
  The proven cap is 170.

JS tests use main's own position function as the callable (`dist/events/bodies.js`), compared with
main's own search (`dist/events/search.js`, the core of `findSignIngresses` and `findStations`).
Times are measured against an independent bisection of the same function, or against its
rate-noise band for stations. tol = 1e-9 d. Both find the same events in every case.

| Search | Events | Evaluations per event, main | ours | Worst time error, main | ours |
|---|---:|---:|---:|---:|---:|
| Sun ingresses, 2000–2020 | 240 | 17.2 | 2.0 | 0.483 ms | 0.040 ms |
| Mercury ingresses, 2000–2006 | 87 | 36.3 | 11.5 | 4.908 ms | 0.040 ms |
| Mercury stations, 2000–2010 | 63 | 28.6 | 9.4 | 3.380 ms | 0.040 ms |

Main's errors come from its stopping rules. Ingresses stop at `|Δλ| < 1e-8°` and
`|Δλ/rate| < 1e-7 d`. Stations stop at a bracket of 1e-7 d. Ours are the JD rounding (one ulp at
JD 2.45e6 is 0.040 ms).

Bench, measured by `node scripts/rewrite/bench.mjs search` (part of `npm run rewrite:check`), arm64
macOS, Node 24, 2026-12-12. Main's position function is the callable on both sides, and each call
is a search from a random start in 1900–2100. The table is median ns per call.

| Workload | main | rewrite | ratio |
|---|---:|---:|---:|
| search.sunIngresses.365d | 1,195,197 | 164,350 | 0.138 |
| search.mercuryIngresses.365d | 4,353,524 | 1,520,759 | 0.349 |
| search.mercuryStations.180d | 717,679 | 316,988 | 0.444 |
| search.mercuryStations.365d | 1,449,275 | 642,386 | 0.443 |
