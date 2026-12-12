(* Earth-rotation physics of Spec.Time, evaluated at build time from celestine.inputs:
   Spec.Time.tidalRate, solarRatio, trace_redistribution, spin_conservation, accel. *)
module I = Celestine_inputs.Earth_rotation

let seconds_per_century = 36525.0 *. 86400.0

(** Fractional spin acceleration ω̇/ω, per Julian year. *)
let spin_acceleration =
  let mu = I.gm_earth +. I.gm_moon in
  let n = I.moon_mean_motion /. 3600.0 *. (3.141592653589793 /. 180.0) /. seconds_per_century in
  let a = Float.cbrt (mu /. (n *. n)) in
  (* L/(Cω) with the reduced mass over Earth's mass = GM_moon/μ (Spec.Time.ang_mom_kepler) *)
  let l_over_c =
    I.gm_moon /. mu *. n *. a *. a
    *. Float.sqrt (1.0 -. (I.moon_eccentricity *. I.moon_eccentricity))
    /. (I.earth_polar_moment *. I.earth_radius *. I.earth_radius *. I.earth_spin)
  in
  let n_sun = 2.0 *. 3.141592653589793 /. (I.sidereal_year *. 86400.0) in
  let a_sun = Float.cbrt (I.gm_sun /. (n_sun *. n_sun)) in
  let field_ratio = I.gm_sun /. (a_sun *. a_sun *. a_sun) /. (I.gm_moon /. (a *. a *. a)) in
  let r = field_ratio *. field_ratio in
  let tide = (1.0 +. r) *. l_over_c /. 3.0 *. (I.moon_tidal_ndot /. I.moon_mean_motion) /. 100.0 in
  let rebound = -.(2.0 /. 3.0) /. I.earth_polar_moment *. I.j2_rate in
  tide +. rebound

(** [Spec.Time.accel]: ΔT curvature, seconds per year². *)
let delta_t_accel = -.spin_acceleration *. 31557600.0