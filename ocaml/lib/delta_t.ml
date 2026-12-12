(* ΔT = TT − UT1 and the TT ↔ UT1 conversions. Spec: formal/Spec/Time.lean (Spec.Time).
   UT means UT1. Separate from Calendar so calendar-only consumers never load the record. *)

module I = Celestine_inputs.Earth_rotation

(* ΔT physics, derived from the inputs (Spec.Time.tidalRate, solarRatio, trace_redistribution,
   spin_conservation, accel). Constant expressions, evaluated once at load. *)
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

(** [Spec.Time.extrap] with signed relaxation time [tau] (years), joined at the knot [x8] (eighths
    of a day from J2000, value [d] seconds, slope [s] seconds/year), at [jd8] (same unit). *)
let extrap tau x8 d s jd8 =
  let t = 2000.0 +. (jd8 /. 2922.0) and te = 2000.0 +. (x8 /. 2922.0) in
  let t0 = I.mean_day_epoch in
  let c = delta_t_accel in
  let p = c /. 2.0 *. (((t -. t0) *. (t -. t0)) -. ((te -. t0) *. (te -. t0))) in
  d +. p +. ((s -. (c *. (te -. t0))) *. tau *. (1.0 -. Float.exp (-.((t -. te) /. tau))))

(** ΔT = TT − UT1 in seconds at a UT Julian Date for a record of knots [xs] (eighths of a day from
    J2000) and [ys] (units of 10⁻⁴ s): [Spec.Time.interp] inside, [Spec.Time.extrap] outside.
    2922 = 8 × 365.25 eighths of a day per Julian year. *)
let delta_t_with (xs : float array) (ys : float array) jd =
  let t = (jd -. 2451545.0) *. 8.0 in
  let n = Array.length xs in
  let x0 = Array.unsafe_get xs 0 and xn = Array.unsafe_get xs (n - 1) in
  if t <= x0 then
    let y0 = Array.unsafe_get ys 0 in
    let s = (Array.unsafe_get ys 1 -. y0) *. 0.2922 /. (Array.unsafe_get xs 1 -. x0) in
    extrap (-.I.residual_relaxation) x0 (y0 *. 1e-4) s t
  else if t >= xn then
    let yn = Array.unsafe_get ys (n - 1) in
    let s = (yn -. Array.unsafe_get ys (n - 2)) *. 0.2922 /. (xn -. Array.unsafe_get xs (n - 2)) in
    extrap I.residual_relaxation xn (yn *. 1e-4) s t
  else begin
    (* largest i with xs.(i) <= t *)
    let lo = ref 0 and hi = ref (n - 1) in
    while !hi - !lo > 1 do
      let mid = (!lo + !hi) lsr 1 in
      if Array.unsafe_get xs mid <= t then lo := mid else hi := mid
    done;
    let xa = Array.unsafe_get xs !lo and ya = Array.unsafe_get ys !lo in
    (ya +. ((Array.unsafe_get ys !hi -. ya) *. ((t -. xa) /. (Array.unsafe_get xs !hi -. xa))))
    *. 1e-4
  end

let delta_t jd = delta_t_with Delta_t_record.eighths Delta_t_record.tenthousandths jd

(** UT1 → TT. *)
let to_tt jd_ut = jd_ut +. (delta_t jd_ut /. 86400.0)

(** TT → UT1 by two fixed-point steps from u = T ([Spec.Time.inverse_two_steps]). *)
let to_ut jd_tt =
  let u = jd_tt -. (delta_t jd_tt /. 86400.0) in
  jd_tt -. (delta_t u /. 86400.0)
