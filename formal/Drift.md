# A certified Kepler drift with perturbations

[Revolutions](Revolutions.md) extends these estimates to the simultaneous
J2000 system, including moving-source work, the cost of a return in phase
and a separate short-arc bound on the Euclidean position error.

[Tide.newton_drift](Principles/NewtonDrift.lean) bounds the error of returning one
Kepler drift for a finite Newtonian system. The inputs to its inequalities are the
initial Cartesian snapshot, the requested elapsed time and proposed bounds. The
trajectory enters the theorem as a solution of the noncollision equations.
The theorem does not prove existence up to an arbitrary date.

The proof has two independently useful parts. One makes a single drift cheap.
The other determines when perturbation substeps can be skipped. This is related
to the use of an exactly solvable flow in
[Antoñana, Makazaga and Murua](https://arxiv.org/abs/1711.06050).
The bounds below are proved in this repository.

## What the numerical example establishes

[DriftExample.lean](DriftExample.lean) takes the J2000 Sun, Earth–Moon barycentre
and Jupiter system barycentre from the test seeds. It translates position and
velocity so that the Sun starts at rest at the origin. All three masses move.
The test uses the solar GM from the massless test particle's relative GM.
It checks the input inequalities on the exact rational values of the seeds.

For **every** elapsed time from −0.1 to +0.1 TDB days, a single two-body drift of
the Earth system relative to the Sun differs from that three-body solution by

| Quantity | Proved upper limit |
|---|---:|
| Absolute position error per Cartesian component | < 100 m |
| Absolute velocity error per Cartesian component | < 0.014 m/s |
| Heliocentric angular separation | < 0.00026″ |

This includes the polynomial solution error. It uses the
[JPL units](https://ssd.jpl.nasa.gov/astro_par.html) of 149597870700 m per AU
and 86400 s per day. The proof derives the perturbing acceleration ceiling
of 10⁻⁸ AU/day² from the snapshot. The test checks a sufficient interval,
without claiming it is the longest acceptable one.

There are no later observations in the proof. Other planets, individual satellites,
relativistic accelerations and the transformation to an apparent direction are
outside the example. Compare [the separate physical experiments](Principles.md#test-of-the-physical-model)
for the consequences of changing those assumptions.

## One rotation yields both position and velocity

Use inertial relative position p in AU and velocity v in AU/TDB day.
Let μ be the sum of the two gravitational parameters and r = ‖p‖.
For a bound noncollision orbit define

```text
σ² = 2μ/r − v·v          a = μ/σ²          n = σ³/μ
R  = r/a                  X = 1 − R         Y = σ(p·v)/μ
Z  = Rv/σ                 W = p/r − (p·v)v/μ
A  = aZ                   B = aW            J = XB − YA
```

[Osculation](Principles/Osculation.lean) and [Reconstruction](Principles/Reconstruction.lean)
prove that (Z,X) and (W,Y) are orthonormal four-vectors, X² + Y² = e²,
and every projected row has norm at most one. For a circular orbit these
formulas need no periapse direction.

Write z = cos u + i sin u, where u is the eccentric anomaly increment. For elapsed
time t and M = nt the unique solution satisfies u = M − Y + Im((X+iY)z).
One complex product per coordinate gives both outputs.

```text
Q = (A+iB)z             R* = 1 − Re((X+iY)z)
p* = Im Q − J           v* = n Re Q / R*
```

[Readout](Principles/Readout.lean) proves equivalence to the Cartesian
[two-body solution](Principles/Gravity.lean). If the error in z has norm δ,
the errors in p*, R* and R*v* are at most aδ per component, eδ and σδ per
component, respectively. Bounding R*v* postpones the division until the
combined radius error is known.

[Lagrange](Principles/Lagrange.lean) removes the need to construct A, B and J
for a one-off query. With c = 1 − Re z, s = Im z, and R the initial normalized
radius, the same result comes from four scalars shared by all three coordinates.

```text
f  = 1 − c/R                g  = (R s + Y c)/n
df = −(n/R)s/R*             dg = 1 − c/R*
p* = f p + g v              v* = df p + dg v
```

This equivalence holds even for the non-unit output of a polynomial.
The determinant f dg − g df equals 1 + (|z|² − 1)/R*. That factor multiplies
every component of angular momentum. The velocities are evaluations of the
physical velocity formula at the estimated rotation. They need no differencing.

For applications that require a point on the original unperturbed conic,
[UnitCircle](Principles/UnitCircle.lean) proves a separate rational projection.
If Re z ≥ 0 take x = 1 + Re z, y = Im z, t = 2y/(x² + y²) and return
(1 − t y, t x). Otherwise apply the same map to −z and negate the result.
The denominator is at least one. This costs a division, preserves angular
momentum exactly over the reals and places the result at some time on the
same orbit. The distance to the desired unit rotation is at most twice
the input error. The numerical example uses the unprojected schedule.

## A polynomial clock

Only the small offset d = u − (M − Y) is updated. Given z and d, set

```text
D = 1 − Re((X+iY)z)       Aᵣ = Im((X+iY)z)       b = Aᵣ − d
h = bD / (D² + Aᵣb/2)     d ← d+h                 z ← z Pₙ(h)
Pₙ(h) = Σ (ih)ʲ/j!    for 0 ≤ j < n
```

The starting denominator is D² + Aᵣ²/2. [Cubic](Principles/Cubic.lean)
keeps D and Aᵣ correlated and uses the sign of the starter correction.
The exact first phase error is at most 9e³/50 for e ≤ 1/2 and e³/75 for
e ≤ 1/16. [Starter](Principles/Starter.lean) and [Correction](Principles/Correction.lean)
account for errors in both coordinates, including the denominator. The later
phase errors satisfy H′ ≤ 11H³/50 + 4ε where H ≤ 0.023 and ε is the previous
rotation error about the current iterate, subject to ε/2 ≤ 0.001.

[OneTurn](Principles/OneTurn.lean) first gives a version with one exact
sine/cosine pair and update lengths 17, 9 and 4. Phase error is at most
3.8 × 10⁻¹⁸ rad for e ≤ 1/2. The following alternative removes that call.

[Quadrant](Principles/Quadrant.lean) starts at x = M − Y, k = ⌊x/(π/2)+1/2⌋
and z = i^(k mod 4) P₂₀(x − kπ/2). Either quadrant at a tie is valid.
For any integer k and reduced input u with |u| ≤ 0.8 the rotation error is at
most 5 × 10⁻²¹ + |kπ/2 + u − x|. The exact reduction leaves room for
5 × 10⁻²¹ rad of reduction error under the starter allowance. This is a
sufficient condition in real arithmetic. It is stringent for binary64.

The [schedule](Principles/Schedules.lean) uses the following polynomial
lengths, counting terms including the constant. The last column bounds the
distance to the true unit rotation, including the phase error.

| Initial eccentricity | Starting length | Update lengths | Phase error in rad | Rotation error |
|---|---:|---|---:|---:|
| 0 | 20 | none | 0 | 1 × 10⁻²⁰ |
| (0, 1/16] | 20 | 10, 3 | 9 × 10⁻¹⁸ | 1.71 × 10⁻¹⁷ |
| (1/16, 1/4] | 20 | 13, 6, 3 | 1.6 × 10⁻¹⁷ | 2 × 10⁻¹⁷ |
| (1/4, 1/2] | 20 | 16, 8, 4 | 1.8 × 10⁻¹⁷ | 2.16 × 10⁻¹⁷ |

[Horner](Principles/Horner.lean) proves that each P can be evaluated as two
independent real Horner chains in −h². All lengths use prefixes of the same
20 reciprocal factorials. There are no fitted coefficients or date tables.
The previous test assigns 6, 18 and 2 of the 26 seeds to its three tiers.
Applying those same tiers uses 72 corrections and 26 reductions. The old
fixed schedules used 74 corrections and 100 full sine/cosine pairs including
readout. These are counts of operations. The cost of the new polynomials
and acceptance checks still needs to be measured on each target.

## When a drift can stand in for the perturbed trajectory

Write the relative acceleration as −μp/r³ + f. With ω = σ/r and
k = (v·f)/σ², [Perturbation](Principles/Perturbation.lean) proves
σ′ = −kσ, n′ = −3kn and

```text
X′ = −ωY + 2kR                     Y′ = ωX + σ(p·f)/μ − kY
Z′ = −ωW + σrf/μ − kZ              W′ = ωZ − ((p·f)v + (p·v)f)/μ
```

The common rotation disappears in [transported coordinates](Principles/Transport.lean).
[Arc](Principles/Arc.lean) constructs its angle as a proof witness. Evaluating
the formula requires no quadrature. The [scaled equations](Principles/Scaled.lean)
give p′ = ωA and B′ = ωA + dB. The shared term also occurs in the clock.
[Chord](Principles/Chord.lean) keeps those cancellations and bounds the
remaining error by the smaller of a short-arc and a whole-circle estimate.

For H = |t|, choose bounds Ω on ω, D on |n′|, S on the norm of the
two shape residuals, P on the position frame residuals and V on the
velocity frame residuals. The last two are per Cartesian component.
[Forcing](Principles/Forcing.lean) proves S ≤ 2F/σ at a point with
‖f‖ ≤ F. [Response](Principles/Response.lean) bounds both scaled frames.
[Envelope](Principles/Envelope.lean) supplies uniform rates from F and
the epoch state. [Barrier](Principles/Barrier.lean) and
[Continuation](Principles/Continuation.lean) exclude a first exit from
the proposed domain, including loss of ellipticity.

With δ = 2.16 × 10⁻¹⁷, [CertifiedDrift](Principles/CertifiedDrift.lean)
gives the following componentwise allowances.

```text
C  = min(2H, ΩH²/2)
U  = (DH²/2 + SC)/(1−e) + δ
ΔR = SH + eU
Δp = PC + aU
Δv = (VH + σU + ΔR |v*|)/(R* − ΔR)
```

Require ΔR < R* and both errors within the caller's budgets. A failed
test leaves the interval undecided. The exact unperturbed drift agrees
with the solution for any number of turns by [exact_drift](Principles/DriftTest.lean).
For nonzero work the H² term can dominate at long times.

[Clearance](Principles/Clearance.lean) proves a sufficient travel radius for
every body simultaneously. For one perturber with parameter g, distances
bounded below by l and r, and pair separation at most L,
[Tide](Principles/Tide.lean) bounds the disturbing acceleration by
|g| min(1/l² + 1/r², L(1/(lr²) + 1/(l²r))). The second expression captures
cancellation for distant sources. Sum these bounds over the other bodies.
The all-pairs travel check itself has quadratic cost. It need not amortize
for one short query.

## Reproduce

From `formal/` with the pinned Lean toolchain, run

```sh
lake build
lake env lean AuditPrinciples.lean
python3 seed_domains.py
lake env lean --root=.lake -o .lake/build/lib/lean/Epoch.olean .lake/Epoch.lean
lake env lean DriftExample.lean
```

The Python step reads the existing test states and emits rational Lean tests.
The final theorem prints its axiom dependencies. Machine rounding, time-scale
conversion, apparent position, long-term integration and observational accuracy
remain separate proof and validation obligations.
