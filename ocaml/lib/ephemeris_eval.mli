(** Evaluation of the derived heliocentric ephemeris (internal).

    Spec: [formal/Spec/Ephemeris.lean] ([Spec.Ephemeris]) and [formal/Spec/Orbit.lean]
    ([Spec.Orbit]): position = |K| e^ρ (cos β (cos λ u + sin λ v) + sin β w), K the Kepler state of
    the mean equinoctial elements, u, v, w its radial, along-track and normal directions, ρ, λ, β
    series in the argument polynomials. Time argument [t]: Julian centuries TDB from J2000.
    Positions in AU, velocities in AU/day, mean ecliptic and equinox of J2000. No domain check:
    the series are derived for 1000–3000 CE (small bodies 1800–2200 CE). Use {!Ephemeris}. *)

(**/**)

val components :
  float array array -> int array -> Ephemeris_types.comp array -> int array -> int array -> float ->
  float array -> float array -> unit
val kepler_sin_cos : float -> float -> float -> float array -> unit
val state : Ephemeris_types.body -> float -> float array -> unit
val vector2 : Ephemeris_types.vec2 -> float -> float array -> unit
