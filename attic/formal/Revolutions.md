# How much of an orbit can we skip?

All claims below concern real arithmetic and the Newtonian initial-value
problem in [Principles](Principles.md). One epoch supplies the masses and
Cartesian states of the Sun, nine planetary-system barycentres, Chiron
(as a test particle) and sixteen other small bodies. Positions are relative
to the Sun on inertial axes, in AU. Time is elapsed TDB days. Angles in
the derivation are radians.

The theorems apply to any differentiable, collision-free solution on the
given interval with those initial conditions. They establish bounds along
that solution. Existence of a solution for the whole interval is a separate
question. The certificates use no post-epoch observations.

## Decisions at J2000

All 26 targets share the following guarantees in both time directions.
A skip evaluates the requested state directly from the epoch, without
integrating any intermediate planetary states.

| Method | Time from epoch | Position, vector norm | Velocity, per axis | Heliocentric direction |
| --- | ---: | ---: | ---: | ---: |
| [Polynomial Kepler drift](RevolutionWindow.lean) | ≤ 330 min | < 100 m | < 0.014 m/s | < 0.00026″ |
| [Same drift plus the initial disturbing acceleration](RevolutionDay.lean) | ≤ 1 day | < 65 m | < 0.0015 m/s | < 0.00026″ |

**330 minutes is the exact whole-minute cutoff for a continuous scan
using the uncorrected drift.** `Full.Window.scan` proves the equivalence
for any solution on the scan interval. `Full.Window.edges` encloses
the Saturn system barycentre's position error in both directions.

| Minutes from the epoch | Lower bound | Upper bound |
| ---: | ---: | ---: |
| 330 | 99.428 m | 99.994 m |
| 331 | 100.033 m | 100.599 m |

`Full.Window.outside` proves the error stays above 100 m from minute 331
through the end of day one, even for an isolated query. The crossing
within that minute and any later re-entry beyond a day remain open.
The corrected one-day guarantee is sufficient. Its maximum remains open.

The less expensive [force-only test](RevolutionShort.lean) uses bounds
that hold over 176 days. It can certify 39 minutes simultaneously and
up to 525 minutes on individual targets. Keeping the initial force
directions in the proof extends the common guarantee to 330 minutes
without changing the predicted state. The corrected drift covers at
least 4.36 times that span with one extra vector per target.

The table below gives the **earlier sufficient test** for single targets.
For every row, the kernel checks acceptance at the listed minute and
rejection at the next minute. A rejected test alone gives no lower bound
on actual error. For any one body both the table and the stronger common
window apply, so its guaranteed interval includes the longer of the two.

| Target | Minutes | Target | Minutes |
| --- | ---: | --- | ---: |
| Mercury | 317 | Vesta | 223 |
| Venus | 371 | 7 | 145 |
| Earth–Moon barycentre | 354 | 10 | 72 |
| Mars | 313 | 15 | 122 |
| Jupiter | 525 | 16 | 96 |
| Saturn | 266 | 31 | 39 |
| Uranus | 371 | 52 | 85 |
| Neptune | 391 | 65 | 46 |
| Pluto | 289 | 87 | 48 |
| Chiron | 75 | 88 | 110 |
| Ceres | 145 | 107 | 49 |
| Pallas | 83 | 511 | 49 |
| Juno | 89 | 704 | 72 |

Numbers in the target column are asteroid designations in the seed file.
For a simultaneous query, all targets can use their own drift from the
same epoch. A proof for one initial state cannot be applied repeatedly
without accounting for accumulated error.

## Which full revolutions are covered?

**The force and clearance certificate covers 176 days either way.**
`Full.returns` proves that only Mercury has a nonzero nominal return
in this interval, and that its only possible turn counts are ±1 and ±2.
The clearance certificate alone makes no claim to high-precision drift.

Let μ be solar GM plus target GM. Define σ² = 2μ/|p| − |v|² and n = σ³/μ.
At a signed nominal return n₀t = 2πk the initial Kepler ellipse returns
exactly to its starting state. We test the cheapest possible answer,
returning that state unchanged. [RevolutionExample](RevolutionExample.lean)
proves the following upper bounds. Both signs of k are included.

| Turns | Absolute duration, days | Earlier phase bound | Revised phase bound | Position per axis | Velocity per axis |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | (87.9, 88) | 0.000997 | 0.000366 | < 42,000 km | < 34 m/s |
| 2 | (175.8, 176) | 0.003486 | 0.001106 | < 106,000 km | < 86 m/s |

The earlier estimate is `Rates.phase`, evaluated with the same full-system
envelope. The phase is the integrated oscillator angle θ, with θ′ = σ/|p|.
The comparison concerns |θ(b) − θ(a) − 2πk|. These proof ceilings
decreased by 63% and 68% respectively. The theorem makes no measurement
of trajectory residuals, apparent longitudes or event times. Neither
return qualifies for a 100 m shortcut under these bounds. The endpoint
test uses no clock solve or small-angle approximation.

## What actually cancels

For a target p and a perturber q of GM m, put g(x) = −mx/|x|³. The
heliocentric disturbing acceleration and its potential are

    f = g(p − q) + g(q)
    U = m/|p − q| − m/|q| + g(q) · p
    U′ = v · f + z
    z = (Dg(q) q′) · p − f · q′

[TidalWork](Principles/TidalWork.lean) derives these identities.
[Cycles](Principles/Cycles.lean) gives, after summing over perturbers,

    |Δσ² + 2ΔU| ≤ 2 B |t|         if |Σ z| ≤ B.

A return to the same potential cancels the endpoint term. A static source
and a closed target path give exact energy return. A moving source can
exchange energy even when the target closes. The mean motion can also
change during a cycle whose net work is zero.

[Opposition](Principles/Opposition.lean) proves a stronger obstruction.
In normalized units put two equal masses m on opposite sides of the unit
circle with angular rate 1 and central GM 1 − m/4. The indirect term makes
the disturbance exactly 3m p/4. Its work is zero at every instant. Yet
the initial ellipse has n₀ > 1 for every 0 < m < 1, so at its nominal
return the true system has turned through less than 2π. Energy alone can
never justify a general return shortcut.

### When does the entire state return?

[SignedReturn](Principles/SignedReturn.lean) gives an exact criterion for
any moving Newtonian system satisfying the envelope. Work alone cannot
give this test. Write u(t) = θ(b) − θ(t), w = θ′ and let v₀ be one
initial Cartesian velocity component. Using the rotating coordinates
in [Reconstruction](Principles/Reconstruction.lean), take the residual
rates in [Scaled](Principles/Scaled.lean) for the corresponding axis.

    Iₚ = ∫ [sin(u) dA + (cos(u) − 1) dB] dt
    Iᵥ = ∫ [cos(u) (dC + v₀ dx) − sin(u) (dD + v₀ dy)] dt

Here dA, dB, dC, dD, dx and dy are the disturbing terms after removing
the common rotation. The limits are a to b, including backwards time.
For an actual oscillator turn u(a) = 2πk,

    p(b) − p(a) = Iₚ
    R(b) (v(b) − v₀) = Iᵥ,    R = |p| σ²/μ > 0.

The state returns exactly if and only if both integrals vanish on all
three axes. For an imperfect return the same test includes explicit
endpoint terms evaluated at u(a). `Return.within_iff` gives the equivalent
inequalities for any per-axis tolerances, including the final radius
factor. The integrals explain what must cancel. Evaluating them along
the unknown solution would defeat the purpose of a computational skip.

`Return.centered` removes any constant per-radian rates analytically.
Take α, β, γ, δ times w out of the four coefficients of the sine and
cosine terms above, in order. The exact contributions at U = u(a) are

    α (1 − cos U) + β (sin U − U)
    γ sin U + δ (cos U − 1).

At a complete turn the velocity contribution vanishes. The position
contribution **retains −2πkβ**. `Return.whole` bounds each remaining
signed residual by its supremum times elapsed time. The result requires
no approximation of a nominal period by an actual period. The numeric
Mercury bounds use the independent potential and chord estimates below.

### The source motion term

The two terms of z have the same linear part in p. Bounding them
independently loses cancellation. [TidalCurvature](Principles/TidalCurvature.lean)
expands the squared norm of their difference using the triangle sides.
With r = |q| and 0 < D ≤ min(r, |p − q|), it proves

    |z| ≤ m |q′| |p|² [1/(r²D²) + 2/(r³D)].

[Exchange](Principles/Exchange.lean) takes the smaller of this and the
separate gradient and tide bounds for each source. On Mercury's 176-day
envelope the total potential swing is at most 2.82 × 10⁻⁹ AU²/day²
and the source term at most 2.06 × 10⁻¹⁰ AU²/day³.

### Cancellation inside the turn

[AverageChord](Principles/AverageChord.lean) proves an upper bound on the
chord for w = θ′ and c = Cw > 0.

    |exp(iu) − 1| ≤ D − c cos u       when 2c(D − c) ≥ 1

Taking u = θ(b) − θ(t) makes the cosine contribution an exact derivative.
Its integral costs at most C |sin(θ(b) − θ(a))|. This vanishes for an
actual integer turn of the oscillator. At a nominal return it is bounded
by C times the unknown phase error itself. For w in [l,h], checking the
two endpoints suffices. Among constant multipliers satisfying this
support inequality the minimax choice is C = 1/√(2lh), D = C(l+h).
The Mercury proof uses the checked rational pair C = 9.7 days, D = 1.45.
Optimality is confined to this family of bounds.

[WholeTurns](Principles/WholeTurns.lean) solves the resulting inequality.
Write S for the oscillator shape disturbance bound, K + L|t| for the
mean-motion deviation bound and J for a lower inverse-clock slope in
the sense |clock(u) − 2πk| ≥ J |u − 2πk|. If J > SC then

    |θ(b) − θ(a) − 2πk| ≤ [(K + SD)|t| + Lt²/2] / (J − SC).

A first estimate P permits J = R₀ − e₀P/2 from the radial derivative
bound, where R₀ = |p₀| σ₀²/μ. The worked example uses J = 1.2. The
endpoint estimates also include changes of the rotating coordinate
basis. [Revolutions](Principles/Revolutions.lean) gives the general
noninteger step, including the finite polynomial approximation, and
uses the smaller available phase bound.

## Establishing the interval without propagated samples

[Mutual](Principles/Mutual.lean) derives the relative equations from
barycentric dynamics. [Annulus](Principles/Annulus.lean) and
[Horizon](Principles/Horizon.lean) use a simultaneous first-exit proof.
The assumptions about acceleration and clearance are discharged together.
A radial band around the Sun can remain useful after an orbit leaves
every small ball around its initial position.

When radial bands overlap, [PairGap](Principles/PairGap.lean) retains only
the inward component of the differential acceleration. The distance ρ
satisfies ρ″ ≥ −Kρ − A. [RadialComparison](Principles/RadialComparison.lean)
compares it with a parabola while Kt² < 2, distinguishing approach from
recession. [Virial](Principles/Virial.lean) supplies a second route from

    (|p|²)″ / 2 = μ/|p| − σ² + p · f.

For approaching pairs the test can switch after 120 days to a proof that
the squared heliocentric radii remain separated over the entire remaining
interval. The first pairwise comparison alone had certified 125 days.
[RevolutionData](RevolutionData.lean) contains rational witness inequalities
for the epoch. [RevolutionTest](RevolutionTest.lean) proves that they imply
the real hypotheses for all 26 targets, 650 directed pairs and 26 force
sums. Witnesses are test inputs, with no role in the equations of motion.

On short intervals [LocalOrbit](Principles/LocalOrbit.lean) compares
accelerations directly. If both radii stay above l, the disturbance
is bounded by F, 2μE/l³ + F ≤ A and At²/2 < E, a first-exit argument
bounds the position error by E and velocity error by A|t| relative to
the exact ellipse. The polynomial readout error is added separately.

### One disturbing acceleration per target

Write K for the [polynomial Kepler drift](Drift.md) at offset t, with
central parameter μ = GM of Sun + GM of target. Compute w = f(0) by
summing all the direct and indirect perturbations at the initial epoch.
The second predictor uses

    p* = K.p + t² w / 2
    v* = K.v + t w.

All queries from this epoch can share w. There is no post-epoch input.
Let Vᵢ bound the distance body i moves in one day, Rᵢ bound its initial
radius from below, and Dᵢⱼ bound the initial pair distance from below.
For |t| ≤ H ≤ 1 day, with time in days, [InitialForce](Principles/InitialForce.lean)
bounds the change of acceleration by H Jᵢ, using

    price(m, v, r) = 2 |m| v / (r − v)³                       for v < r
    Jᵢ = Σⱼ≠ᵢ [price(mⱼ, Vᵢ + Vⱼ, Dᵢⱼ) + price(mⱼ, Vⱼ, Rⱼ)].

Each price bounds a change in a single inverse-square field. The first
term allows both bodies to move. The second accounts for the acceleration
of the Sun. [RevolutionDayData](RevolutionDayData.lean) checks the
denominators against squared initial distances. The generalized test is

    2μ (E + H² F / 2) / l³ + H Jᵢ ≤ A,     H² A / 2 < E.

Here l bounds both radii from below and F bounds |w|. The first term
accounts for the change in the solar field, including the offset already
added to the predictor. Using F/2 in place of H² F/2 is sufficient in
the checked examples. For H = 1, E = 4.3 × 10⁻¹⁰ AU and
A = 8.5 × 10⁻¹⁰ AU/day² suffice for every target.

### Proving failure as well as success

The same proof bounds the distance from the *uncorrected* drift on
both sides. With P the Euclidean position error allowance including the
polynomial evaluation, the reverse triangle inequality gives

    | |p(t) − K.p| − t² |w| / 2 | < P.

[RevolutionNetData](RevolutionNetData.lean) and [RevolutionNet](RevolutionNet.lean)
bracket each inverse-cube coefficient by squaring against the exact
rational seed coordinates. They sum signed vectors before taking the
norm. The grid used to propose brackets exists only in the proof.
For Saturn, 25.382 ≤ 10⁹ |w| ≤ 25.384 in AU/day². Every other target
has 10⁹ |w| ≤ 16. For H = 0.23 days, the Saturn residual fits within
1.86 × 10⁻¹² AU plus polynomial error. That is tight enough to decide
the two adjacent minutes. The prediction is identical across targets.
The Saturn index in the proof selects the witness to failure.

For elapsed magnitude T in [331/1440, 1] days, a lower bound in AU is

    T² (25382 − 303 T − 0.1) / (2 × 10¹²) − 82 × tolerance.

Here `tolerance` is the [readout allowance](Principles/Readout.lean).
This cubic increases on the whole interval. The true error need not
be monotone for this exclusion to hold.

## Reproduce

Run `./formal/revolutions.sh` from the repository with the pinned Lean
toolchain on PATH. It rebuilds the proofs, audits their axioms and
regenerates the rational test inputs from the existing J2000 states.
Reading and converting the seed file in Python remains outside Lean.
The numeric theorems print their transitive axioms.

The model omits relativistic and nonspherical forces, individual satellite
dynamics, and the observation pipeline. It makes no prediction about
residuals against Horizons. No binary64 implementation, elapsed CPU
time or production skip policy is certified by these results.
