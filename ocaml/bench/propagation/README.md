# Five small bodies from one epoch

On `ocaml-rewrite` the public Ephemeris uses the continuous fit. This experiment evaluates a second implementation on the same apparent-position, light-time, precession, Earth and speed code. Its only trajectory inputs are one six-component barycentric state at JD 2451545.0 TDB per object and the gravitational parameters. The 3,221 reference observations are test data.

## Physical and numerical model

The integration includes the Sun, eight planetary-system barycentres, Pluto's system, the sixteen massive asteroids in SB441-N16, and massless Chiron. It uses Newtonian pair accelerations and the leading solar Schwarzschild correction. Each pair uses one reciprocal cubed distance to update both accelerations. Inputs are in AU and TDB days on fixed ecliptic J2000 axes. The observer supplies TT, with the two-term TT-to-TDB conversion at each geometric sample. [JPL small-body perturbations](https://ssd.jpl.nasa.gov/horizons/news.html), [DE440 gravitational parameters](https://naif.jpl.nasa.gov/pub/naif/generic_kernels/pck/gm_de440.tpc), [NASA time conversion, equations 3–4](https://ntrs.nasa.gov/api/citations/20220014814/downloads/NASA%20TP%2020220014814%20final.pdf).

One initial state for each target sufficed to improve the measured accuracy. The other twelve massive asteroid perturbers mattered. With only the four massive target asteroids, an eight-point Adams predictor/corrector at a two-day step missed Pallas by 8.117″ and Ceres by 6.302″ on the exterior suite. Halving the step yielded 8.117″ and 6.290″. Adding the twelve perturbers at the original step brought those maxima to 0.249″ and 0.324″. All initial states were queried at J2000 before measuring the errors.

The retained Störmer method evaluates one force field per two-day step after seven startup steps. The starter uses fourth-order Runge–Kutta at one eighth of the mesh spacing. Integrating a degree-seven acceleration interpolant against the triangular kernel gives successive position increments. A separate integral of the same interpolant supplies endpoint velocity for Hermite output and the relativistic term. The mesh spacing is signed for backward integration. The production interval under comparison spans approximately 1600–2500. This experiment has that explicit date limit. Point-mass barycentres, the approximate relativistic model, the shared observer and numerical integration all contribute to the residual. Agreement with Horizons measures agreement with its orbital solution.

A scan holds two short rolling histories, one for each direction from J2000. It can reuse every completed step. Every grid point has the same initial conditions, predecessor and arithmetic in a scan and a cold query. Interpolation only reads those states. This gives equivalence by induction on the grid index, including for retarded times and the centered speed stencil. An unordered batch sorts indices by distance from the epoch and restores caller order. The native and JS tests compare exact outputs with fresh queries, including duplicates, dates across the seed and dates close to grid boundaries. This argument covers reuse of a given numerical method. The method's physical accuracy is a separate measurement.

## Accuracy

Maximum great-circle error in arcseconds over 2,800 held-out true-of-date directions inside the original interval, 400 independent mean-of-date boundary and exterior samples, and 21 new Chiron observations around the three closest Saturn passages found on a 30-day survey. The closest sampled range was 1.091 AU. The directions are geocentric. Maxima include native and Melange. Range and longitude-speed columns use the 400 rows with independent references for those quantities.

| Body | Fit angle | Propagated angle | Fit / propagated range (km) | Fit / propagated rate (″/day) |
|---|---:|---:|---:|---:|
| Chiron | 0.745 | 0.338 | 17,716 / 229 | 0.2371 / 0.0032 |
| Ceres | 0.931 | 0.384 | 1,814 / 414 | 0.1077 / 0.0121 |
| Pallas | 0.782 | 0.255 | 536 / 257 | 0.2917 / 0.0117 |
| Juno | 0.832 | 0.239 | 663 / 334 | 0.1823 / 0.0122 |
| Vesta | 0.847 | 0.525 | 1,035 / 291 | 0.0485 / 0.0116 |

Halving the Störmer step from two days to one changed the apparent direction by at most 0.061″ on the 400 boundary and exterior cases. On the 21 Saturn-encounter observations alone, the maxima were 0.457″ for the fit and 0.149″ for propagation. Native and generated JS agreed to better than 0.00005″ in propagated direction on the measured dates.

## Timings and size

Darwin arm64, Node 20.20.2 and 24.14.1, native OCaml 5.4.1 release. Each cell gives fit / propagation in **milliseconds**. Seven fresh processes per cell. The clock starts before creating the query state, after loading the module or executable. It includes the first coefficient decode, all steps from J2000, and every observation with speed. The 30-day scan requests hourly output. Both 180-day scans request daily output. Every scan returns all five bodies. Native numbers are from the Node 24 comparison leg.

| Workload | Node 20 | Node 24 | Native |
|---|---:|---:|---:|
| Cold Chiron, +100 years | 0.880 / 181.4 | 0.790 / 177.3 | 0.017 / 29.7 |
| Cold five bodies, −100 years | 1.97 / 178.3 | 1.29 / 161.1 | 0.067 / 27.9 |
| Cold five bodies, +100 years | 1.95 / 174.5 | 1.17 / 182.2 | 0.066 / 28.0 |
| 30 days hourly from J2000 | 18.78 / 17.58 | 13.52 / 12.73 | 4.54 / 3.24 |
| 180 days daily from J2000 | 11.64 / 17.22 | 5.73 / 8.59 | 1.32 / 1.17 |
| 180 days daily from +100 years | 10.31 / 185.52 | 5.00 / 172.66 | 1.29 / 31.00 |

The first full-force Adams predictor/corrector needed 671 ms on Node 24 and 84 ms native for the five-body +100-year query. The single-force Störmer step, pair accumulation in local scalars and fixed-width array accesses brought this to 182 and 28 ms. A trial extrapolating slower forces every sixteen days shifted one test direction by 20.2″. An encounter guard brought the eight-day variant within 0.003″ of the dense force evaluation on the exterior grid, but its additional work made the measured native cold query slower. The retained path evaluates all pairs on every step.

| Size in bytes | Fit | Propagation |
|---|---:|---:|
| Five-body consumer, minified / gzip-9 | 100,284 / 76,630 | 18,999 / 8,799 |
| Full Ephemeris replacement build, minified / gzip-9 | 232,523 / 168,471 | 149,465 / 100,932 |
| Stripped native fixture reader, same entry point | 1,834,512 | 1,768,648 |

The full-package measurement rebuilds a disposable copy with the alternative kernel wired into the existing API. It does not publish an alternative package. The 67,539 gzip-byte saving is measured on the entire browser import. Executable sizes depend on the target and linker.

## Reproduce

Run from the repo root, with the corresponding Node binary on PATH. The comparison uses the checked-in J2000 seeds and held-out observations offline.

```sh
dune build --profile release ocaml/bench/propagation/runner.exe @ocaml/bench/propagation/melange @ocaml/bench/propagation/runtest
node ocaml/bench/propagation/measure.mjs
node ocaml/bench/propagation/package-size.mjs
```

`measure.mjs --accuracy-only` also runs the step-halving and scan-equivalence checks. `seeds.py` reproduces the initial state queries and masses. `encounters.py` reproduces the independent encounter observations using the test generator's Python environment. Horizons can revise its orbital solutions. The committed numbers identify the inputs used for these measurements.
