# Mathematical foundations

For the new ephemeris design, start with [the public equations and proof map](Ephemeris.md)
and [the propagation experiments](Principles.md). Run `python3 ephemeris_coverage.py` here to
build the theory and check the map against both interfaces. The entries below cover the
current implementation and earlier investigations.

- [Time: civil calendar arithmetic, rounding and benchmarks](Calendar.md)
- [Time: sidereal rotation, time zones and remaining proof obligations](Time.md)
- [Time: UT1 ↔ TT inverse bounds and Earth rotation observations](DeltaT.md)
- [Ephemeris kernel, error bounds and timings](Harmonics.md)
- [Analytic ephemeris, join certificates and independent state checks](Analytic.md)
- [Ephemeris binary64, deployed table certificates and Cartesian continuity](Verification.md)
- [Longitude crossings and interval exclusion](#longitude-crossings)

For new or revised numerical kernels, define the quantities, units, domain and operation order in Lean first. Prove the identity or error bound before implementing the change. Record the assumptions about machine arithmetic, check the shipped targets against the specification, and measure physical model error against observations. Each linked audit states its coverage.

## Longitude crossings

`Celestine.lean` proves the geometry and interval exclusion used by the OCaml rewrite.
The proof project has its own pinned Lean and mathlib versions. It adds zero bytes to the
published packages. From this directory run:

```sh
lake exe cache get
lake build
python3 check_bounds.py
```

## From the ray to the search

For a projected vector of positive length, longitude equals target α modulo one turn
exactly when the signed cross product with the target ray vanishes and the dot product
is positive. The dot product excludes the antipode. The ephemeris already gives
longitude. In those coordinates the same predicate is simply λ = α + 360k in degrees.

Let f be a cheap, continuous, unwrapped model for λ on a TT interval [a,b]. Suppose
|λ−f| ≤ E throughout and |f″| ≤ M in degrees/day². Every crossing lies inside the
following **angular** interval for some integer k:

```
margin = E + M (b−a)² / 8
min(f(a), f(b)) − margin ≤ α + 360k ≤ max(f(a), f(b)) + margin
```

The factor 1/8 follows from the maximum deviation of a twice-differentiable curve
from its endpoint chord. It is attained at the midpoint for a quadratic. The model
λ itself may reverse. Only strict clearance excludes a block. The test retains an
exact endpoint or a tangency. Lean proves the two-sided enclosure, the first whole-turn
candidate and their composition in `skip_interval`. In OCaml one binary search of
the sorted targets finds the nearest candidate across *all* rays, including the seam.

## Where the OCaml code uses it

The [direct solar inverse](Harmonics.md#solar-inversion) handles unambiguous mean-frame
solar windows. Other fixed-longitude searches for the Sun and six lunar node/apogee models use the screen
when both TT endpoints lie within JD 2378497–2524594. Other trajectories and moving
targets use the existing search. The coefficient check reads the shipped OCaml tables
offline and uses rational arithmetic. The bounds apply to these model equations.

| Model | Centre | Maximum departure used in audit | Block |
|---|---|---:|---:|
| Sun | Constant and secular VSOP longitude terms | 1.983261° including radius-dependent aberration | 128 days |
| North/south node | Mean-node polynomial, offset 180° for south | Zero for mean, ≤2.3585° for true | 64 days |
| Lunar apogee | Mean-apogee polynomial | Zero for mean, ≤2.6647° for true | 64 days |

The runtime rounds the departure bounds up to 2°, 3° and 4°. The lunar centre
curvatures are below 3.14×10⁻¹² and 1.56×10⁻¹¹ degrees/day² respectively.
Optional nutation adds at most 0.005388° and less than 0.00922°/day. The complete
solar model advances less than half a turn in 128 days and has strictly positive
speed throughout. Its retained blocks can therefore be searched in a single arc.
Retained lunar blocks keep the existing cadence and station logic.

The Lean proofs cover real arithmetic with stated hypotheses. The coefficient audit
and the generated programs are separate links in the verification chain. The code
also reserves 0.000001° for numerical and endpoint tolerance. Native, JS and
independent search comparisons exercise the binary64 implementation. A formal
floating-point refinement proof of OCaml, Melange, or the trigonometric routines
would be additional work.

## Timing accuracy

The existing Horizons event fixtures contain 44 solar seasons and 12 solar ingresses.
The same dates are available in both equinoxes. Errors below use seconds of TT.

| Reference | Cases | Maximum absolute error | RMS error |
|---|---:|---:|---:|
| Horizons, mean equinox | 56 | 2.667 s | 1.634 s |
| Horizons, true equinox | 56 | 3.056 s | 1.683 s |

All 112 fixture epochs matched the preceding search exactly in JS. Native and JS
returned identical binary64 TT dates on all 112 comparisons. Across 84 longer comparison windows,
all 708 event records agreed on target, direction and TT epoch with the preceding
rewrite on both Node majors. For the reversing lunar points, a separate three-hour
mesh and bisection on the public longitude recovered all 42 tested crossings within
0.000041 s. That last comparison measures solver error against the same physical
model. `timing_error` proves that angular residual ε implies a timing difference
of at most ε/m days wherever the absolute speed has a positive lower bound m and
a constant sign. At a station this conversion requires separate analysis.

## Runtime and size

Apple M5, Node 20.20.2 / 24.14.1, native OCaml 5.4.1 release build. Median
microseconds per completed query, previous rewrite → screened rewrite. Nine
rotated batches per workload after calibration. Each query starts from its TT
bounds and targets. Timings exclude program startup.

| Fixed-target search | Events | Node 20 | Node 24 | Native |
|---|---:|---:|---:|---:|
| Sun, one target over ten years | 10 | 601.8 → 121.2 | 615.0 → 123.8 | 260.6 → 53.3 |
| Sun, twelve targets over one year | 12 | 121.3 → 102.7 | 124.0 → 105.1 | 52.3 → 44.3 |
| True north node, empty 180 days | 0 | 278.5 → 0.303 | 230.6 → 0.262 | 106.2 → 0.139 |
| True north node, three targets over ten years | 6 | 6096.5 → 577.5 | 4966.1 → 513.0 | 2341.9 → 242.3 |

On the shared public annual solar ingress API, main c71bcc7e9572 / previous
rewrite / new rewrite took 1024 / 134 / 114 µs on Node 20 and 959 / 124 / 105 µs
on Node 24. All returned 12 ingresses. Main has no public arbitrary-target
crossing function with the same signature.

| Neutral browser import | Minified bytes, before → after | gzip-9 bytes, before → after |
|---|---:|---:|
| findCrossings | 232876 → 233899 | 169005 → 169457 |
| Full Events | 276405 → 277385 | 186498 → 186904 |

To repeat, preserve the previous JS distribution and release native runner, then
build the new distribution and native runner. The benchmark accepts the path to
the previous events.js followed by the two optional native executables. Use
`--main-ingresses` to build main from a git archive and time the shared API.

```sh
npm --prefix ocaml/js run build
dune build --profile release ocaml/bench/longitude_bench.exe
node ocaml/js/bench-longitude.mjs path/to/previous/dist/events.js \
  path/to/previous/longitude_bench.exe _build/default/ocaml/bench/longitude_bench.exe --main-ingresses
```
