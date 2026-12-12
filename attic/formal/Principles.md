# A first-principles ephemeris

[Principles.lean](Principles.lean) is a separate Lean target. Its only external library is mathlib.
The [public equation map](Ephemeris.md) connects a finite system of physical centres to
the public observables. The dynamics use simultaneous initial states and physical constants,
without dated trajectories or fitted orbital tables. For the conventional lunar points only,
the target reuses the short symbolic laws in `Celestine.LunarLaws`. The [earlier audit](Verification.md)
concerns the code that ships today.

The [certified drift](Drift.md) develops this model further. It replaces repeated
trigonometric evaluations with small polynomials, reconstructs velocity from the
same rotation and gives a sufficient test for omitting perturbation substeps.
The [three-body example](DriftExample.lean) checks that test from an epoch snapshot.
The [complete-revolution proofs](Revolutions.md) cover every nominal return
within 176 days of the J2000 snapshot of the 27-body Newtonian system. They
also establish an exact 330-minute cutoff for a simultaneous scan using the
uncorrected polynomial drift. One shared initial acceleration per target
extends the guarantee to a full day in either direction.

There are three distinct claims to check.

1. Does a formula solve the stated equations? Lean checks the identities over the reals.
2. How far can a finite computation depart from that solution? Lean gives sufficient conditions
   for a whole step. A particular executable must still establish those conditions and roundoff.
3. How well do the equations describe the Solar System? Only comparison with external evidence
   addresses this. The reference here is a JPL numerical ephemeris, itself a physical model
   constrained by observations. See [Park et al. on DE440 and DE441](https://ssd.jpl.nasa.gov/doc/Park.2021.AJ.DE440.pdf).

## One state, two ways to evolve it

Use fixed inertial axes, positions in AU, velocities in AU per TDB day and μ = GM in AU³/day².
The independent variable is signed elapsed TDB days from a common epoch. Public Celestine input
remains TT. Conversion between the two time coordinates is outside this target.

### Isolated elliptic orbit

Take relative position p and velocity v with μ the sum of the two gravitational parameters.
Require μ > 0, nonzero separation, negative energy and eccentricity e < 1. This includes
circular and equatorial orbits. No orientation angles are needed.

```text
a = 1/(2/|p| − (v·v)/μ)      n = √(μ/a³)
x = |p|/a                    y = (p·v)/(na²)       e² = (1−x)²+y²
M = n Δt                     C(u) = u − (1−x) sin u + y (1−cos u)
R = C′(u)                    A = C″(u)
```

[Kepler](Principles/Kepler.lean) proves that C(u) = M has exactly one solution, with
R ≥ 1−e, du/dM = 1/R and absolute phase error at most |C(u)−M|/(1−e).
Removing integer turns preserves the solution modulo the same number of turns.
[Drift](Principles/Drift.lean) and [Gravity](Principles/Gravity.lean) give the Cartesian solution.

```text
f = 1 − (1−cos u)/x                 g = x sin u + y (1−cos u)
P = f p + g v/n                      V = n/R (f′ p + g′ v/n)
P(0) = p      V(0) = v      |P| = a R      P′ = V      V′ = −μP/|P|³
```

The bounded g replaces M − (u − sin u), avoiding the subtraction of two potentially large
elapsed phases. Position and velocity share the same solution. Compare the
[classical Lagrange coefficients](https://orbital-mechanics.space/time-since-periapsis-and-keplers-equation/the-lagrange-coefficients.html).

[Solver](Principles/Solver.lean) and [FastClock](Principles/FastClock.lean) start at M−y.
One sine/cosine pair provides both R and A. Set z = (M−y)−u+A. Newton adds z/R.
Halley adds zR/(R²+Az/2). The proof includes lower bounds on the denominators.
The schedules below all meet a common absolute phase target of 4 × 10⁻¹⁷ rad in exact arithmetic.

| Eccentricity upper limit | Newton updates | Faster schedule | Faster phase error bound, rad | Epoch seeds using this row |
|---|---:|---|---:|---:|
| 1/16 | 3 | 2 Halley | 4 × 10⁻¹⁷ | 6 |
| 1/4 | 4 | 3 Halley | 3.5 × 10⁻²³ | 18 |
| 1/2 | 5 | 1 Newton then 3 Halley | 1.6 × 10⁻²⁰ | 2 |

[Eligibility](Principles/Eligibility.lean) gives a sufficient test for the bound using rational
arithmetic and no square root. [seed_domains.py](seed_domains.py) reads the exact dyadic values of
the test inputs, subtracts the solar state in rational arithmetic and has Lean verify each proposed
tier and both schedules. There are 100 versus 74 updates, or 126 versus 100 sine/cosine pairs
including the final state. This counts calls for the two fixed schedules, with no assertion about
CPU speed or optimality. A new osculating state needs its own test. Large-phase reduction and
binary64 rounding could exceed the real-arithmetic bounds.

The [new clock](Principles/Schedules.lean) also covers all three domains. Its
[readout](Principles/Readout.lean) needs no final trigonometric evaluation.
The proof now includes the error of updating the rotation and its effect on
the next correction. See [the schedules and error bounds](Drift.md).

### Mutual gravity

[Interactions](Principles/Interactions.lean) starts with the point-mass equations for a finite set.

```text
pᵢ′ = vᵢ                  vᵢ′ = −Σⱼ≠ᵢ μⱼ (pᵢ−pⱼ)/|pᵢ−pⱼ|³
```

One reciprocal distance and one vector supply both directions of a pair. The two impulses cancel
after mass weighting. A massless test body still feels every other mass. Transforming to a moving
origin subtracts its acceleration. The difference between the true relative orbit and an exact
Kepler drift obeys a derived perturbation equation. An Encke identity avoids subtracting nearly
equal central accelerations. This permits testing split methods such as the ones discussed in
[Rein and Tamayo](https://arxiv.org/abs/1506.01084). The numerical test below uses direct Taylor integration.

Write Xₖ for the kth derivative divided by k! at the current epoch and [XY]ₖ for convolution.
For each separation r = pᵢ−pⱼ define q = r·r and w = q⁻³ᐟ². The identity 2qw′ = −3q′w gives

```text
w₀ = 1/(q₀ √q₀)
wₖ = −Σₗ₌₁…ₖ (2k+l) qₗ wₖ₋ₗ /(2k q₀)                  k ≥ 1
(pᵢ)ₖ₊₂ = −Σⱼ≠ᵢ μⱼ [rw]ₖ / ((k+1)(k+2))
```

[Taylor](Principles/Taylor.lean) derives the recurrence. [System](Principles/System.lean)
proves that any two smooth collision-free Newtonian solutions with the same initial states have
the same position coefficients at **every** order. The shared recurrence
`Kinematics.corrected_order` accepts any additional smooth acceleration, including
velocity-dependent terms whose series have been established. That result alone gives no convergence radius
and assumes solutions exist. [Sharing](Principles/Sharing.lean) proves that reverse-pair weights
agree at all orders and pairs the equal terms of each square convolution. For 27 bodies that gives
351 unordered pairs instead of 702 directed interactions per order. At degree 18 the squared
distance uses 81 distinct scalar products across orders 0 to 16, down from 153 per pair.
[Remainder](Principles/Remainder.lean) differentiates the predictor and bounds truncation in
either direction using the first omitted normalized derivative **over the step**.
For background see [Biscani and Izzo on Taylor integration](https://arxiv.org/abs/2105.00800).

### Leading solar relativity

For heliocentric p and v, write U = μ/|p| and V = v·v, here with the solar μ only.
The model assumes a first post-Newtonian test-particle Lagrangian in the weak-field isotropic convention.

```text
L = V/2 + U + (V²/8 + 3UV/2 − U²/2)/c²
δa = μ/(c² |p|³) ((4U−V)p + 4(p·v)v)
```

[Relativity](Principles/Relativity.lean) proves the gradients of the correction and the
order-reduced Euler–Lagrange identity. This uses the Newtonian solar acceleration inside
the derivative of the first-order momentum. [Solar](Principles/Solar.lean) derives the
acceleration coefficients at every order, using qw = 1/|p| and q′ = 2p·v.
[SolarModel](Principles/SolarModel.lean) applies the extra force to the non-solar bodies only.
This retains the dominant solar term described in [Iorio, equation 1](https://arxiv.org/pdf/gr-qc/0502020).
It omits relativistic interactions between the other bodies, the Sun's relativistic recoil,
figure effects, tides and nongravitational acceleration.

### Resolving a binary system

[Binary](Principles/Binary.lean) splits a barycentre into two bodies with mass fraction
f = μ₂/(μ₁+μ₂). Apply the same transform to all position and velocity components.
For barycentre c and relative state d the two states are c−fd and c+(1−f)d.
Lean proves both inverse maps and cancellation of the internal forces in the centre.
The external acceleration is the mass-weighted sum at the two distinct positions.
Uniform and first-order spatial variations give the point-centre result. Curvature survives.

[binary_test.py](binary_test.py) replaces the Earth–Moon barycentre by Earth and Moon.
It uses one extra relative J2000 state and the [DE440 mass ratio](https://naif.jpl.nasa.gov/pub/naif/generic_kernels/pck/gm_de440.tpc).
The resolved system has 28 bodies, 378 unordered pairs and 1,568 raw bytes of initial data
at seven binary64 numbers per body. It also needs the physical constants below.

### Corrections tested separately

[Quadrupole](Principles/Quadrupole.lean) takes the gradient of an oblate body's potential
per unit gravitational parameter. Use pole z, height h = z·p, radius r and K = J₂R².

```text
U₂ = K/2 (r⁻³ − 3h²r⁻⁵)
∇U₂ = 3K/(2r⁷) ((5h²−q)p − 2hqz)            q = r², r⁻⁷ = q w³
```

The test applies the mutual Earth–Moon correction with a fixed J2000 Earth pole.
[Locked](Principles/Locked.lean) adds the Moon's degree-two field in the idealized case
of perfect alignment. The long axis is parallel to p, the other two perpendicular.
Its effective radial coefficient is (J₂+6C₂₂)R². The derivation applies the gradient
with fixed axes before substituting the alignment. Both fields share the existing r⁻⁷.
The Earth GGM02C and Moon LP150Q permanent-tide constants come from
[JPL D-32296](https://ssd.jpl.nasa.gov/doc/lunar_cmd_2005_jpl_d32296.pdf).

[PostNewtonian](Principles/PostNewtonian.lean) uses equation 27 of
[Park et al.](https://ssd.jpl.nasa.gov/doc/Park.2021.AJ.DE440.pdf#page=5)
with β = γ = 1. In the first-order terms substitute the Newtonian source acceleration aⱼ.
For r = pᵢ−pⱼ, y = vᵢ−vⱼ and U the sum of the positive Newtonian potentials excluding self,
the correction to body i from j becomes

```text
H = 4Uᵢ + Uⱼ + |vᵢ|² − 2|y|² + 3/2 ((r·vⱼ) q w)² + (r·aⱼ)/2
δaᵢⱼ = μⱼ w/c² (H r + (4 r·y + r·vⱼ) y + 7/2 q aⱼ)
```

Lean proves equivalence to the expanded equation, the shared terms on pair reversal,
and the all-order scalar products and convolution formula. With an isolated stationary
source this recovers the earlier solar term. The test **replaces** the solar approximation
when enabling the general term. The numerical test also compares the compact acceleration
with a direct evaluation of the expanded equation at 25 reproducibly perturbed initial states,
using all 756 directed interactions. That check uses no Horizons trajectory as an oracle.

[Spin](Principles/Spin.lean) adds the Sun's fixed pole and derives the common factors for
its quadrupole and the Lense–Thirring acceleration. For the latter, use heliocentric p and v,
spin pole z, and k = GMₛ Cₛ Rₛ² ωₛ/c². Then Ω = k q r⁻⁷(3hp−qz) and δa = 2Ω × v.
The force does no work in this frame. Inputs are from the
[DE440 constants](https://ssd.jpl.nasa.gov/ftp/eph/planets/ascii/de440/header.440) and
[Park et al., equations 37–39](https://ssd.jpl.nasa.gov/doc/Park.2021.AJ.DE440.pdf#page=8).
The test enables solar oblateness and frame dragging together, so their individual
contributions are unresolved.

## When a computational shortcut is safe

The step proof works for a twice-differentiable candidate, including a polynomial or an
isolated orbit. It assumes the solution of the chosen ODE exists throughout the step.
Use a positive clearance dᵢⱼ between each pair, position and velocity allowances Eᵢ and Vᵢ,
and an acceleration error budget Aᵢ. All inequalities must hold throughout the proposed
interval. Checking only at the two ends is insufficient.

1. For a predicted separation r, show |r| ≥ dᵢⱼ+Eᵢ+Eⱼ.
   [Stability](Principles/Stability.lean) bounds the difference of two inverse-square fields
   by 2|μ|/d³ times their separation error, even if the chord joining their endpoints
   crosses the origin. [Defect](Principles/Defect.lean) sums this feedback over pairs.
2. [Residual](Principles/Residual.lean) allows any nonnegative approximate inverse cube w.
   The acceleration penalty is at most `|μ| |1−q³w²| / q`, with q = r·r.
   Setting w to zero charges the full magnitude of a skipped interaction. With polynomials
   the numerator can be bounded after cancellation by an absolute coefficient sum.
   Add the discrepancy between the candidate acceleration and the reduced force.
3. For the solar term, [Sensitivity](Principles/Sensitivity.lean) groups the velocity factors
   into a linear operator on the gravitational field with norm at most 4U+3|v|².
   [SolarError](Principles/SolarError.lean) and [SolarModel](Principles/SolarModel.lean)
   bound the change due to both position and velocity. Add that allowance when testing
   the corrected model.
4. The resulting total must fit Aᵢ. With h the absolute step in days and initial errors
   Pᵢ and Sᵢ, require `Pᵢ + h Sᵢ + h² Aᵢ/2 < Eᵢ` and `Sᵢ + h Aᵢ < Vᵢ`.
   [Control](Principles/Control.lean), [Certificate](Principles/Certificate.lean) and
   [Step](Principles/Step.lean) prove that a first exit is impossible in either time direction.
   Use `Control.step` for Newtonian dynamics or `Control.perturbed` with
   `Solar.variation_bound` for the extra force.

This is a sufficient criterion. A failed test says nothing about the actual error. A successful
real-arithmetic test still needs outward-rounded numerical enclosures before a program can use
it to skip work. The experiment below has no such per-step certificate.

## From a state to a direction

[LightTime](Principles/LightTime.lean) defines the geometric signal delay as the unique
fixed point τ = |pₜ(t−τ)−pₒ(t)|/c under a global Lipschitz bound below light speed.
With r the retarded line of sight, v the target velocity at emission and b the observer
velocity at reception, Lean proves

```text
τ′ = r·(v−b)/(c |r| + r·v)           r′ = (1−τ′) v − b
```

[Sky](Principles/Sky.lean) differentiates a local longitude and derives a geometric retrograde
test without inverse trig or division. Positive time-dependent rescaling cancels in the rate.
[Aberration](Principles/Aberration.lean) verifies the scaled Lorentz transformation, preservation
of a light ray, and its derivative for an accelerating observer. For context see the
[Hipparcos treatment of stellar aberration](https://vizier.cfa.harvard.edu/vizier/ftp/cats/more/HIP/cdroms/docs/vol3/ch12.pdf).

[Accuracy](Principles/Accuracy.lean) converts a Cartesian allowance E smaller than the candidate
range R into an angular error at most arctan(E/√(R²−E²)). It also gives a margin for the
sign of the projected area. If the uncertainty spans zero, a sign cannot be certified.
A direction at zero range and a longitude at an ecliptic pole remain undefined.

## Test of the physical model

[orbit_test.py](orbit_test.py) propagates the same [J2000 initial states](../ocaml/bench/propagation/seeds.py)
in both directions with NumPy. Its only trajectory inputs are the epoch states of the Sun,
nine planetary systems including Pluto, and 17 small bodies. Each body has six state components
and one gravitational parameter. At binary64 width these inputs occupy 1,512 raw bytes.
This excludes the solver, shared constants, encoding and packaging.

The test freezes the time grid and computes the predictions before loading the
[Horizons vectors](../ocaml/gen/small_bodies/vectors.py). All 47,502 body-date pairs are
outside the initial epoch. They played no role in setting the initial conditions or coefficients
of these equations. The five primary small bodies overlap an earlier fit archive. The nine systems
and twelve additional asteroids were queried after the original solar model was frozen.
The later force comparisons used the same grid, so they are exploratory comparisons.
All measure agreement with Horizons. None is a fresh set of telescope observations.

The first comparison covers Chiron, Ceres, Pallas, Juno and Vesta at 1,827 four-day grid dates per body,
from −3652.5 through +3651.5 TDB days around JD 2451545.0. Directions are heliocentric geometric
J2000 ecliptic rays. Velocity error is the Euclidean length of the difference of Cartesian
velocities. Each cell reports the maximum over its own sample set.

| Model | Direction, arcsec | Velocity, m/s | Worst direction |
|---|---:|---:|---|
| Isolated Kepler | 8,131.584 | 664.8514 | Juno at JD 2448860.5 |
| Newtonian, 27 bodies | 0.224902 | 0.0194043 | Pallas at JD 2448204.5 |
| Newtonian plus solar 1PN | 0.00344312 | 0.000301878 | Ceres at JD 2448124.5 |

| Maximum distance from epoch | Body-date pairs | Kepler, arcsec | Newtonian, arcsec | With solar 1PN, arcsec |
|---|---:|---:|---:|---:|
| 4 days | 10 | 0.00295925 | 3.82 × 10⁻⁸ | 3.70 × 10⁻¹⁰ |
| 32 days | 80 | 0.225039 | 6.89 × 10⁻⁶ | 8.74 × 10⁻⁸ |
| 366 days | 915 | 43.4388 | 0.00503942 | 0.000096815 |
| 3652.5 days | 9,135 | 8,131.584 | 0.224902 | 0.00344312 |

Changing from degree 18 with steps up to four days to degree 20 with steps up to two days
changed the solar model by at most 3.24 × 10⁻⁸ arcsec and 3.06 × 10⁻⁹ m/s on this grid.
Both runs share algorithms, inputs and force law. Agreement is a sensitivity check only.

### Wider test and resolving the Earth–Moon system

The wider check uses all 26 heliocentric targets, with the same 1,827 dates each. That adds
16,443 system-barycentre and 21,924 perturber samples to the original 9,135. This exposed two
issues hidden by the five-object test.

- The 4-day degree-18 and 2-day degree-20 integrations differed by 0.000946″ on Mercury.
  From here on use degree 20 with steps ≤ 2 days, checked against degree 22 with steps ≤ 1 day.
  This reduced the maximum discrepancy between the two runs for the solar point model to
  0.000000705″. It does not bound either trajectory against the exact ODE solution.
- The Earth–Moon barycentre reached 1.64050″ error. Keeping its initial state and total mass
  while resolving the Earth and Moon cut this to 0.000243″. This model change costs one
  initial relative state and a mass fraction. It also exposes a separate error in the actual
  Earth-to-Moon vector.

The following are worst direction errors in arcseconds. The columns use geometric directions
in the fixed frame. Only the final column is **geocentric**. The centre is compared to the
independent Horizons system vector. The lunar direction uses the difference of the observed
Moon and Earth vectors. The individual maxima may occur on different dates.

| Model in order of testing | Mercury | Earth–Moon centre | Earth | Moon from Earth |
|---|---:|---:|---:|---:|
| Point systems, solar 1PN | 0.002639 | 1.640497 | — | — |
| Resolve Earth and Moon | 0.002627 | 0.000243 | 0.003443 | 110.429 |
| Add mutual Earth J₂ | 0.002627 | 0.000261 | 0.000834 | 21.3421 |
| Replace solar 1PN with general 1PN | 0.004817 | 0.0000526 | 0.000140 | 3.39614 |
| Add aligned lunar J₂ and C₂₂ | 0.004816 | 0.0000526 | 0.0000706 | 0.817975 |
| Add solar J₂ and spin | 0.000146 | 0.000224 | 0.000246 | 0.818089 |

The solar shape and spin help Mercury but slightly worsen several other directions. The
five primary small bodies go from 0.003443″ in the point-system solar approximation to
0.003459″ in the complete experiment. Each test uses one set of equations for all dates.
There is no selection by which model best matches a reference.

| Complete experiment | Max direction error, arcsec | Max velocity error, m/s | Max direction change on refinement, arcsec |
|---|---:|---:|---:|
| Nine system barycentres | 0.00127548 (Mars) | 0.00014030 | 0.00000114 |
| Five primary small bodies | 0.00345894 (Ceres) | 0.00030149 | 0.000000062 |
| Twelve other perturbers | 0.00048002 | 0.00003129 | 0.000000048 |
| Earth, heliocentric | 0.00024627 | 0.00007059 | 0.000000157 |
| Moon, heliocentric | 0.00207580 | 0.00349285 | 0.00000121 |
| Moon, geocentric | 0.818089 | 0.00352334 | 0.000461 |

The geocentric lunar ray is far shorter than the heliocentric Moon ray, so similar
Cartesian errors produce much larger angles. These results leave the source of the
last 0.818″ unresolved. The model omits polar motion, time-dependent orientation and
libration, higher gravity moments, dissipation and most asteroids. The comparison
cannot assign the remaining error to any one omission.

## Reproduce and inspect

Run from `formal/` with the pinned Lean toolchain and Python with NumPy.
The vector reader uses the repository cache and can fetch missing JPL responses.
The last three commands are offline numerical experiments once the cache is populated.
[relativity_test.py](relativity_test.py) runs all three general 1PN comparisons and may take several minutes.

```sh
lake build Principles
lake env lean AuditPrinciples.lean
python3 seed_domains.py
lake env lean --root=.lake -o .lake/build/lib/lean/Epoch.olean .lake/Epoch.lean
lake env lean DriftExample.lean
python3 orbit_test.py
python3 binary_test.py
python3 relativity_test.py
```

[AuditPrinciples.lean](AuditPrinciples.lean) checks transitive axiom dependencies of declarations
under `Principles`, including private helpers. Only `propext`, `Quot.sound` and `Classical.choice`
are permitted. The rational seed tests use `decide +kernel`. Reading the test inputs and
generating those exact rationals in Python are outside Lean.

## Remaining work before replacing the ephemeris

- Turn the real step criterion into validated bounds for actual generated polynomials.
  Prove the arithmetic path, including every coefficient encoding, rounding operation,
  trigonometric call and dispatch decision. The Python experiment has no such proof.
- Establish the intended physical domain and error budget. The experiment uses planetary
  system barycentres except in the Earth–Moon split. Body-centre solutions for other systems
  require more physics and initial conditions.
- Instantiate the [coupled step criterion](Principles/EnclosedFlow.lean) with actual
  interval enclosures for the residual, separations and Jacobian. The theory proves
  bounded variation on compact collision-free domains. It supplies no numerical
  Jacobian maximum for the real Solar System. The earlier NumPy tests use a subset
  of these dynamics and do not exercise the complete observation chain.
- Measure the resolved model independently, including time, frame, body-centre and
  topocentric conventions. The observation equations and their derivatives have
  [explicit domains](Ephemeris.md). Their physical residuals require separate data.
- Benchmark cold dates, scans, body subsets, native OCaml, Melange and the actual browser
  bundle only after the proof gate. Direct propagation from a single epoch costs more work
  as the requested date gets farther away. No deployment decision follows from the raw input size.
