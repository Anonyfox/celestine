(* Precession, obliquity, nutation and sidereal time. Spec: formal/Spec/Frames.lean (Spec.Frames),
   derived from the oracle of Spec.Dynamics by ocaml/gen/frames_gen.ml (frames_data.ml).
   Angles in degrees unless stated; T in Julian centuries from J2000. *)

module Fd = Frames_data

let arcsec_to_deg = 1.0 /. 3600.0
(** Mean obliquity ε_A of the ecliptic at T (TT centuries): the derived polynomial. *)
let mean_obliquity_t t = Fd.obliquity_deg t

let mean_obliquity jd_tt = mean_obliquity_t ((jd_tt -. 2451545.0) /. 36525.0)

(** Earth Rotation Angle at a UT1 Julian Date ([Spec.Frames.era], [era_whole_days]): only the
    day fraction enters with factor one, so precision is kept for any JD. Degrees in [0, 360). *)
let earth_rotation_angle jd_ut1 =
  let d = jd_ut1 -. 2451545.0 in
  let f = jd_ut1 -. Float.floor jd_ut1 in
  Numerics.norm_deg (360.0 *. (f +. 0.7790572732640 +. (0.00273781191135448 *. d)))

(** Greenwich mean sidereal time at a UT1 Julian Date: ERA (day fraction exactly, [era_whole_days])
    plus the derived GMST − ERA polynomial, fused into one degree value and one normalisation.
    The precession part uses T of the same date (UT1 for TT changes it by < 0.0002″). *)
let gmst jd_ut1 =
  let d = jd_ut1 -. 2451545.0 in
  let t = d /. 36525.0 in
  let f = jd_ut1 -. Float.floor jd_ut1 in
  let v = (360.0 *. (f +. 0.7790572732640 +. (0.00273781191135448 *. d))) +. Fd.gmst_minus_era_deg t in
  v -. (360.0 *. Float.floor (v /. 360.0))

type nutation = { longitude : float; obliquity : float }

(** Nutation in longitude and obliquity (degrees) at T: Σ (ps + pst T) sin θ + pc cos θ and
    Σ (ec + ect T) cos θ + es sin θ over the kept terms (truncation bound in frames_data), θ an
    integer combination of the five fundamental arguments. One fast sincos per argument
    (Spec.Numerics.FastTrig); the generated straight-line series forms every term by complex
    products (Spec.Numerics.sinCosMul, Spec.Frames.combination). *)
let nutation_t t =
  let e = [| 0.0; 0.0; 0.0; 0.0; 0.0; 0.0; 0.0; 0.0; 0.0; 0.0 |] in
  Numerics.sin_cos_into (Fd.arg_l_rad t) e 0;
  Numerics.sin_cos_into (Fd.arg_lp_rad t) e 2;
  Numerics.sin_cos_into (Fd.arg_f_rad t) e 4;
  Numerics.sin_cos_into (Fd.arg_d_rad t) e 6;
  Numerics.sin_cos_into (Fd.arg_om_rad t) e 8;
  let g i = Array.unsafe_get e i in
  let r = Fd.nutation_series t (g 0) (g 1) (g 2) (g 3) (g 4) (g 5) (g 6) (g 7) (g 8) (g 9) in
  { longitude = r.dpsi *. arcsec_to_deg; obliquity = r.deps *. arcsec_to_deg }

let nutation jd_tt = nutation_t ((jd_tt -. 2451545.0) /. 36525.0)

(** True obliquity ε_A + Δε (degrees). *)
let true_obliquity jd_tt =
  let t = (jd_tt -. 2451545.0) /. 36525.0 in
  mean_obliquity_t t +. (nutation_t t).obliquity

(** Greenwich apparent sidereal time: GMST + equation of the equinoxes Δψ cos ε_A. Degrees. *)
let gast jd_ut1 =
  let t = (jd_ut1 -. 2451545.0) /. 36525.0 in
  let eps = mean_obliquity_t t *. 0.017453292519943295 in
  Numerics.norm_deg (gmst jd_ut1 +. ((nutation_t t).longitude *. Float.cos eps))

(** Local sidereal time from a Greenwich sidereal time and an east longitude (degrees). *)
let[@inline] local_sidereal_time gst east_longitude = Numerics.norm_deg (gst +. east_longitude)

(** Apparent sidereal time (degrees, UT1 [jd_ut1]) and true obliquity (degrees, TT [jd_tt]) from one
    nutation evaluation at TT: GMST + Δψ cos ε_A and ε_A + Δε (as [gast] and [true_obliquity]; the
    nutation's argument differs by ΔT, below 1e-6″). *)
let apparent_frame jd_ut1 jd_tt =
  let t = (jd_tt -. 2451545.0) /. 36525.0 in
  let n = nutation_t t and eps_a = mean_obliquity_t t in
  (Numerics.norm_deg (gmst jd_ut1 +. (n.longitude *. Float.cos (eps_a *. 0.017453292519943295))), eps_a +. n.obliquity)
