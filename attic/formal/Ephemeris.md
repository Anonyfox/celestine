# Ephemeris equation coverage

This is the specification for the proposed real-valued model on `ocaml-rewrite`.
It covers the public calculations in the two language interfaces. A row identifies
the equation and what Lean actually proves about it. A name match alone establishes
no equivalence with the executable. [Verification.md](Verification.md) tracks that
separate problem for the current implementation.

## Public calculations

Names in the last two columns live under `Principles`. A dash means that a
calculation is internal in that language. Wrappers share the same formula.
The three methods on the object returned by `atTT` are counted separately.

| Calculation | OCaml | JS | Equation | Proofs |
|---|---|---|---|---|
| Identity and selection | body_name | CelestialBody DEFAULT_BODIES | Body.tag Body.defaults | Body.complete Body.distinct |
| Epoch and options | at_tt positions_at | atTT | Sky.epoch Sky.atTT | Sky.options Sky.disabled |
| Apparent position | get_position position_at | getPosition atTT.position | Sky.result | Sky.certified Sky.domain Sky.distance Sky.Common.result_eq |
| Sun | sun_at get_sun_position | getSunPosition atTT.sun | Sky.ray | Sky.physical Sky.speed Sky.spherical |
| Mercury | mercury_at get_mercury_position | getMercuryPosition atTT.mercury | Sky.ray | Sky.physical Sky.speed Sky.spherical |
| Other physical centres | - | getMoonPosition getVenusPosition getMarsPosition getJupiterPosition getSaturnPosition getUranusPosition getNeptunePosition getPlutoPosition getChironPosition getCeresPosition getPallasPosition getJunoPosition getVestaPosition | Sky.ray | Sky.physical Sky.speed Sky.spherical |
| Ordered and keyed batches | get_all_positions | getAllPositions getAllPositionsObject | Sky.batch Sky.keyed | Sky.lookup Sky.by_key |
| Mean node | - | getMeanNode getMeanNodeLongitude | DateFrame.meanNode Point.ray | Point.path Point.readout antipode opposite |
| Periodic node | - | getTrueNode getNorthNode getTrueNodeLongitude getSouthNodeLongitude | named Point.ray | Point.path Point.readout antipode opposite |
| Mean apogee | - | getMeanLilith getLilith getMeanLilithLongitude | DateFrame.meanApogee Point.ray | Point.path Point.plane |
| Periodic apogee | - | getTrueLilith getTrueLilithLongitude | named Point.ray | Point.path Point.plane |
| Osculating axes | Lunar_orbit.elements | lunarOrbit | Sky.lunarOrbit | Lunar.ascending Lunar.conic Lunar.apogee Sky.osculating |
| No date switches | model_boundaries | - | Sky.switches | Sky.local_angle Sky.continuous_speed |
| Phase from positions | phase_of_positions | - | Direction.phaseOf | Phenomena.cosine_rule Phenomena.phase_formula Phenomena.triangle Phenomena.bounds |
| Lunar phase | moon_phase | getMoonPhase | Sky.phase | Sky.from_phase Sky.phase_bounds |
| Observation | observe observer_at | observeBody observerAtInstant | Sky.observe | Sky.from_site Sky.altitude_range Site.geometry Site.angles |
| Centre separation | pair_geometry angular_separation | angularSeparation | Sky.pair | Sky.pair_limits Sky.distances Phenomena.pair_frame |
| Disk radius | disk_radius | - | Phenomena.disk | Physical.positive Phenomena.disk_units Phenomena.limb |
| Limb, twilight or fixed altitude | horizon_altitude altitude_residual_at | - | Phenomena.threshold Sky.altitude | Phenomena.upper_limb Sky.horizon_event |
| Hour angle | hour_angle_at Frames.hour_angle | - | Site.west | Site.angles |
| Unit constants | Frames.au_km Frames.earth_radius_km | - | Site.auKM Site.radiusKM | Site.units |
| Vector algebra | Frames.sub Frames.dot Frames.norm Frames.cross | - | dot length cross | length_sq reverse_triangle lagrange normal_left normal_right |
| Spherical input | Frames.spherical_vector | - | Direction.sphere | Direction.length_sphere Direction.recover Direction.latitude_range |
| Mean and true tilt | Frames.mean_obliquity Frames.true_obliquity | meanObliquity trueObliquity | DateFrame.epsilon | Direction.angular_inputs |
| Nutation in longitude | Frames.nutation_longitude | nutationInLongitude | DateFrame.nutation | Direction.angular_inputs DateFrame.z_speed |
| Ecliptic to equatorial | Frames.equatorial | equatorialVector | Direction.Place.equatorial | Direction.convert Direction.equatorial_range DateFrame.x_dot |
| Site preparation | Frames.site Frames.site_at Frames.prepare_site | - | Site.degreesSite Site.theta Site.origin | Site.angle_unit Site.ellipsoid Site.angle_rate Site.parallax |
| Horizon coordinates | Frames.horizontal | - | Site.observe | Site.horizon_metric Site.geometry Site.angles |
| Unnormalized site ray | Frames.direction | - | Site.localDirection | Site.shared Site.restored |
| Altitude with custom threshold | Frames.altitude_residual | - | Site.custom | Site.custom_zero |
| Angle between vectors | Frames.separation | - | Direction.separation | Direction.pair Direction.invariant |
| Spherical tangent | Frames.angular_radius | - | Phenomena.angularRadius | Phenomena.tangency |

## Proof chain

Start at [Sky.certified](Principles/Ephemeris.lean) for the combined statement.
Fix a model, labels, one simultaneous seed, a connected open interval of
solutions and a regular measurement. The result is independent of which
solution or valid emission bracket is used. It has a displayed longitude in
[0°, 360°), latitude in [−90°, 90°], a continuous longitude speed in degrees
per TT day and a retrograde flag equivalent to negative oriented area.
Speed is the derivative of a local angle in degrees whose wrap agrees with
the displayed longitude in a neighbourhood. A wrapped real number itself can
jump at 360°. Disabling speed sets it to zero and clears the flag.

### 1. Dynamics from a simultaneous seed

- [Resolved](Principles/Resolved.lean) defines the first-order system. Position is in AU,
  velocity in AU per TDB day and GM in AU³ per TDB day². All centres share
  barycentric inertial axes aligned with the equatorial reference frame.
  A state also includes three principal axes and mantle and core angular
  momenta per unit mass. Principal and fluid moments per unit mass are positive.
  The spin pole and gravity moments must be expressed in the matching frames.
- In compact notation let `rᵢⱼ = pᵢ − pⱼ`. Then `pᵢ′ = vᵢ` and
  `vᵢ′ = −Σⱼ GMⱼ rᵢⱼ/|rᵢⱼ|³ + a₁PN + Σⱼ GMⱼ (gⱼ(rᵢⱼ) − gᵢ(−rᵢⱼ)) + a_spin`.
  Each sum excludes self. The point-mass correction uses Newtonian source
  acceleration inside the 1/c² terms. [PostNewtonian](Principles/PostNewtonian.lean)
  proves the reduced evaluation, exchange and stationary-source identities.
  [Spin](Principles/Spin.lean) checks the transverse solar term.
  These terms use the force conventions in [Park et al., Eqs. 27 and 37–39](https://ssd.jpl.nasa.gov/doc/Park.2021.AJ.DE440.pdf).
- Use a separate centre for every resolved planet and satellite. Never add
  its system barycentre as another mass. `Resolved.barycentre` proves the
  inverse from system barycentre and satellite offsets. `primary_rate`
  gives the corresponding velocity. A zero-GM test particle exerts no field.
- The field `g` above is the gradient of the nonspherical potential per GM,
  plus the tide response. [BodyField](Principles/BodyField.lean) checks the
  Cartesian derivative for **any finite** choice of static moments, degree
  at least two. [SolidHarmonics](Principles/SolidHarmonics.lean) equates the
  recurrence to unnormalized associated Legendre terms without a
  Condon–Shortley phase. [Frame.spherical](Principles/Longitude.lean)
  constructs the coordinates for a physical frame even on its axis. The
  degree-two identity independently recovers the J₂ and sectoral conventions.
  For background see [Montenbruck and Gill, chapter 3](https://ftp.space.dtu.dk/pub/nio/Macau/Montenbruck_2000_SatelliteOrbits.pdf#page=77).
- [Attitude](Principles/Attitude.lean) uses `axis′ = ω × axis`, recovering
  angular speed from momentum projected onto the principal axes. The
  proofs cover reaction torque, the rotating Euler equations, the sign
  of core–mantle dissipation and total angular momentum of the two rotors.
  [TidalResponse](Principles/TidalResponse.lean) differentiates the
  gravity of the bulge with respect to a co-rotating delay at zero.
  The raising displacement changes by `ω × r − v` per day of lag.
  Retaining the constant and linear terms needs one state and no prior
  history. The self-interaction dissipates for a passive response.
  This is a first-order constitutive law. The proof gives no finite-lag
  remainder or bound on the physical error of this simplified interior.

### 2. Existence, uniqueness and safe steps

[Variation](Principles/Variation.lean) and [Coupled](Principles/Coupled.lean)
prove continuous differentiability of the full right-hand side away from
coincident centres, including the changing orientation, individual matter
terms and their coupling. [PhysicalFlow](Principles/PhysicalFlow.lean)
proves local existence and uniqueness on both sides of the epoch. A
right-handed orthonormal frame stays right-handed and orthonormal, and
strict exterior conditions hold on a neighbourhood. The extension used
by the ODE proof outside the rotation group has no role in the physical
dynamics. [Determinacy](Principles/Determinacy.lean) extends uniqueness
over a connected open common interval and through solar bending, observer
motion and light time even for different valid history windows.

For a proposed path `y`, let `δ` bound the initial error and `ε` bound
`‖y′ − F(y)‖` throughout a step. In a closed tube of radius `R` around
`y`, bound the operator norm of the **full** Jacobian by `K`. The norm
is the maximum absolute component after expressing every state coordinate
in the fixed units above. The proof admits either time direction. A
sufficient condition for span `h` is

```text
δ + (K R + ε) |h| < R
```

[StepBound](Principles/StepBound.lean) proves bounded variation on compact
collision-free regions and a first-exit test. [EnclosedFlow](Principles/EnclosedFlow.lean)
applies Picard–Lindelöf to the error about the proposed curve. For a continuous
candidate derivative and collision-free tube this gives existence and an
error strictly below `R` throughout the closed step, with one-sided derivatives
at the endpoints. Physical use additionally requires exterior distances for
the chosen gravity fields. A bound on the Jacobian exists on compact separated
regions. Its numerical value, the trial residual and a successful sequence
of steps for an actual seed remain to be certified. No earlier numerical
skip window for a simpler force model transfers automatically.

### 3. Clocks, light and orientation

- [AstroTime](Principles/AstroTime.lean) uses days relative to JD 2451545.
  TT is the public input. The seven-term geocentric [USNO Circular 179,
  Eq. 2.6](https://aa.usno.navy.mil/downloads/Circular_179.pdf#page=29)
  gives the TDB argument for dynamics. For |TT centuries| ≤ 5, Lean bounds
  the modeled correction by 0.001755 s and the departure of the rate from
  one by 4 × 10⁻¹⁰. These bound the correction itself. They say nothing
  about its residual against an independent time ephemeris.
- [Reception](Principles/Reception.lean) requires a finite differentiable
  target history with speed ≤ `kc`, where `0 ≤ k < 1`. The history before
  reception must exceed the instantaneous distance divided by `c(1−k)`.
  Then `τ = |target(t−τ) − earth(t)|/c` has a unique in-window solution.
  Its derivative includes the moving receiver. Endpoint extension is used
  only in the existence proof, never for the reported emission state.
- [Optics](Principles/Optics.lean) uses first-order finite-source monopole
  deflection with the Sun at reception, outside singular alignment, in the
  [ERFA light-deflection convention](https://raw.githubusercontent.com/liberfa/erfa/master/src/ld.c)
  before its limiter. Solar self-deflection is omitted. Annual and diurnal
  aberration use the [Lorentz direction transform](Principles/Aberration.lean).
  The transported apparent direction retains the geometric retarded range.
  The compatibility flags for aberration and light time leave this definition
  unchanged. [ApparentPlace](Principles/ApparentPlace.lean) derives range and
  longitude rates through the receiver acceleration and clock change.
- [DateFrame](Principles/DateFrame.lean) uses active rotations, the
  [Fukushima–Williams angles](https://raw.githubusercontent.com/liberfa/erfa/master/src/pfw06.c)
  and [IAU 2006 mean obliquity](https://raw.githubusercontent.com/liberfa/erfa/master/src/obl06.c).
  A short 13-term nutation in longitude and nine terms in tilt define the
  true frame. `z_speed` checks the additive angular rate of the last rotation.
  [RayContinuity](Principles/RayContinuity.lean) and [PublicRate](Principles/PublicRate.lean)
  establish continuity through every optical correction, frame rate and
  point law. Physical speed continuity needs dynamics at emission and reception.
- [RateError](Principles/RateError.lean) converts errors on the final ray
  and its derivative into a longitude-speed allowance in degrees/day.
  The projected denominator must be bounded away from zero. The result
  certifies retrograde if the entire interval is negative and non-retrograde
  if its lower endpoint is nonnegative. It leaves an interval spanning both
  signs undecided. Obtaining the input ray enclosures from a rounded
  propagator remains a separate obligation.

### 4. Public geometry and conventions

[PublicSky](Principles/PublicSky.lean), [Contracts](Principles/Contracts.lean)
and [Interface](Principles/Interface.lean) tie the catalogue, ordered
and keyed queries, reporting units, flags, clocks and input conversions to
one geometric model. The default frame is mean ecliptic and equinox of date.
The TT-only observer path takes the matching UT1 from [Time](DeltaT.md).
The paired path accepts UT1 and TT together. Consistency of that pair is an
input condition. A day in the dynamical equations is 86,400 seconds.

- [Directions](Principles/Directions.lean) proves spherical reconstruction,
  positive-scale invariance and the atan2 separation identities. The vector
  angle requires two nonzero rays. Latitude remains defined on the axis.
  Longitude and longitude speed need a nonzero ecliptic projection.
  `Sky.checked` excludes singular longitude. Its logical option specifies
  the domain, with no change to exception handling in either package.
- The six lunar points have zero physical range. Mean node and mean
  apogee are secular conventions. The named true node and true apogee
  reuse the short 17- and 15-term [periodic definitions](Celestine/LunarLaws.lean).
  Their derivatives are exact for those definitions. The JS aliases
  `getNorthNode` and `getSouthNodeLongitude` use the periodic nodes.
  Catalogue `NorthNode` and `SouthNode` use the mean nodes, and `getLilith`
  means mean apogee. [Longitude](Principles/Longitude.lean) proves the
  antipodal wrap as well as equality of the lifted and displayed directions.
- The independent [osculating query](Principles/LunarAxes.lean) uses
  instantaneous inertial relative position and velocity and combined
  Earth–Moon GM. Its axes are the ascending intersection of the orbit
  with the ecliptic and the opposite eccentricity vector. The apogee
  requires a bound, eccentric orbit. A coplanar orbit has no unique
  ascending node. Both reported longitudes require nonzero projections.
- [Site](Principles/Site.lean) uses east-positive longitude, geodetic
  latitude, elevation in metres, a biaxial ellipsoid, [ERA](https://raw.githubusercontent.com/liberfa/erfa/master/src/era00.c),
  [GMST06](https://raw.githubusercontent.com/liberfa/erfa/master/src/gmst06.c)
  and the leading equation of the equinoxes. The observer ray subtracts
  the site, applies the eastward boost and restores its topocentric
  range. At a geographic pole the specified longitude selects a meridian.
  The physical domain excludes a zero ray, superluminal motion, undefined
  hour angle at the celestial pole and undefined azimuth at zenith or nadir.
  Computations needing fewer coordinates may admit a wider domain.
- [Phenomena](Principles/Phenomena.lean) proves the tangent triangle for
  spherical radii at or outside the limb, signed horizon residuals and
  upper-limb conventions. Twilight thresholds use −6°, −12° and −18°.
  Standard rise and set use 34 arcminutes of fixed refraction. The lunar
  phase formula describes a spherical illuminated disk using two positions
  in one frame at the same epoch. The rays and Moon–Sun displacement must
  be nonzero. Waxing uses elongation in [0°, 180°).

## Reproduce

From `formal/` with the pinned toolchain and Python 3, run

```sh
python3 ephemeris_coverage.py
lake env lean -DwarningAsError=true EphemerisExamples.lean
sh revolutions.sh
```

The [inventory check](ephemeris_coverage.py) reads the OCaml declarations,
the exported lunar module and the JS declarations. It rejects missing,
duplicate or stale entries in the map. Lean checks the catalogue and its
physical subset against those names, resolves definitions and theorem
references and [audits transitive axioms](AuditPrinciples.lean).
[Exact examples](EphemerisExamples.lean) check a receding target with
delay 1/2 day and delay rate 1/4, reversal at zero longitude, a circular
equatorial orbit, and illumination at both syzygies. The final command
rebuilds the earlier, separate J2000 regression examples. These checks
leave production code unchanged.

## Boundary of the result

Coverage counts interface entries whose **real equations** are specified.
The map is a human-reviewed association. Its checker cannot tell whether a
theorem expresses the intended scientific convention or whether the existing
OCaml wrappers execute it. Identity, defaults and model-switch metadata are
included for traceability. The propagated trajectories themselves need no
per-date position table. Empirical inputs still include initial states, GM,
radii, orientation and interior parameters, gravity moments and the compact
time, frame and named-point conventions.

The system is a proposed physical approximation. It does not reproduce all
effects in DE440. The choice of resolved satellites, asteroids and moments,
time-scale and orientation residuals, additional relativistic delays,
high-order tides, polar motion, atmospheric variation and detailed limb
shapes all affect comparison to observations. The choice of IAU 2006
obliquity, direct state derivatives, exact diurnal boost and removal of
fitted trajectory corrections may shift outputs from the rewrite.

There is no certified multi-century seed, bound on discrepancy against
nature or proof of the deployed binary64 operations in this target.
Independent held-out observations, interval and roundoff certificates for
each numerical path, and native and generated JS comparisons must precede
a production replacement. The measurements in [Principles.md](Principles.md)
apply to the earlier experimental system.
