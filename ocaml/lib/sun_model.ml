(* VSOP87D Earth longitude in the dynamical equinox of date. The constant
   FK5 longitude offset and radius-dependent solar aberration are arcseconds
   (Meeus, Astronomical Algorithms, chapters 25 and 32). *)
let[@inline always] series full terms tau = Harmonics.series ~full ~leading:0 ~mean:0. terms tau

let apparent l r =
  (l /. Angular_geometry.radians) +. 180. -. ((0.09033 +. (20.4898 /. r)) /. 3600.)

let angular_rate dl r dr =
  (dl /. Angular_geometry.radians) +. (20.4898 *. dr /. (3600. *. r *. r))

(* Unwrapped mean-frame longitude preserves the revolution count for inversion. *)
(* OrbitKernel.solar_rate. A longitude-only search never needs latitude. *)
let sample full t =
  let tau = Vsop.tau t in
  let l, dl = series full Solar_series.longitude tau
  and r, dr = series full Earth_series.radius tau in
  (apparent l r, angular_rate dl r dr)

let longitude t = fst (sample false t)
let track t = sample true t

let position ~include_speed ~include_nutation tt =
  let jd = Time.jd_of_tt tt in
  let tau = Vsop.tau jd in
  let l, dl = series include_speed Solar_series.longitude tau in
  let b, _ = series false Solar_series.latitude tau in
  let r, dr = series include_speed Earth_series.radius tau in
  let rad = Angular_geometry.radians in
  let centuries = Time.to_julian_centuries jd in
  let nut t = Nutation.longitude (Time.to_julian_centuries t) in
  let longitude =
    apparent l r +. if include_nutation then Nutation.longitude centuries else 0.
  in
  let speed =
    if not include_speed then 0.
    else
      angular_rate dl r dr
      +.
      if include_nutation then
        (nut (jd +. Observation.step) -. nut (jd -. Observation.step))
        /. (2. *. Observation.step)
      else 0.
  in
  let fk5_argument =
    l +. Angular_geometry.pi -. (centuries *. (1.397 +. (0.00031 *. centuries)) *. rad)
  in
  let latitude = (-.b /. rad) +. (0.03916 /. 3600. *. (cos fk5_argument -. sin fk5_argument)) in
  Observation.observed_position longitude latitude r speed

(* The constant and secular VSOP terms give the mean orbit. Restoring the
   largest periodic term twice seeds Newton within minutes throughout the
   modern interval. Only the complete apparent longitude defines the root. *)

let mean t = Solar_series.origin +. ((t -. Time_constants.j2000_epoch) *. Solar_series.motion)

let time_at_longitude goal =
  let linear =
    Time_constants.j2000_epoch +. ((goal -. Solar_series.origin) /. Solar_series.motion)
  in
  let seed t =
    linear
    -. Solar_series.amplitude /. Solar_series.motion
       *. cos (Solar_series.phase +. (Solar_series.frequency *. Vsop.tau t))
  in
  let t = seed (seed linear) in
  let l, v = track t in
  (* The full-model derivative is effectively constant over the remaining
     few minutes. Evaluate the full longitude until the JD stops moving. *)
  let rec refine previous t =
    let next = t -. ((longitude t -. goal) /. v) in
    if next = t || next = previous then t else refine t next
  in
  refine t (t -. ((l -. goal) /. v))
