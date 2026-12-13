(* Events on apparent ecliptic longitudes of date: stations, sign ingresses, seasons, lunar phases,
   aspect times, void-of-course Moon. Spec: formal/Spec/Events.lean (Spec.Events), on the kernels of
   formal/Spec/Search.lean (Spec.Search) and the positions of Spec.Ephemeris and Spec.Moon.
   Times: TT Julian Dates. Every crossing is complete given the curvature bound M ≥ |λ″|
   (Spec.Search.safe_step) and the rate error; every station given the station step. *)

open Ephemeris

(** Bound on |λ″| (°/day²) over 1000–3000, mean or true equinox: 1.5× the maximum measured on this
    model ([Spec.Events.longitude_accel_bound] bounds it physically; the test re-measures it). *)
let curvature = function
  | Sun -> 0.001 | Moon -> 0.8 | Mercury -> 0.3 | Venus -> 0.065 | Mars -> 0.023 | Jupiter -> 0.0055
  | Saturn -> 0.003 | Uranus -> 0.0015 | Neptune -> 0.001 | Pluto -> 0.001
  | NorthNode | SouthNode | Lilith -> 1e-5 | TrueNorthNode | TrueSouthNode -> 0.085 | TrueLilith -> 3.3
  | Chiron -> 0.0031 | Ceres -> 0.012 | Pallas -> 0.02 | Juno -> 0.015 | Vesta -> 0.013

(** Smallest time between stations (days), 0.8× the minimum measured on this model over
    1000–3000; NaN for bodies without stations (the Sun, the Moon, mean points never station; the
    true points' speed flickers through zero within hours, so their stations are not defined). *)
let station_step = function
  | Mercury -> 15.8 | Venus -> 32.0 | Mars -> 47.0 | Jupiter -> 93.0 | Saturn -> 106.0 | Uranus -> 118.0
  | Neptune | Pluto -> 124.0 | Chiron -> 101.0 | Ceres -> 72.0 | Pallas -> 59.0 | Juno -> 57.0 | Vesta -> 67.0
  | _ -> Float.nan

(* the analytic speed agrees with the longitude's derivative within 2.3e-6 °/day (module 5 exam) *)
let rate_error = 1e-5
let tol = 1e-6

let longitude b ~nutation : float -> Search.sample -> unit =
 fun t s ->
  let p = position ~speed:true ~nutation b t in
  s.value <- p.longitude;
  s.rate <- p.longitude_speed

(* λ_a − λ_b in [0, 360), sharing Earth's state; for a fixed longitude [b] is None *)
let difference a (b : body option) fixed ~nutation : float -> Search.sample -> unit =
 fun t s ->
  match b with
  | Some b ->
    let ps = positions ~speed:true ~nutation [| a; b |] t in
    s.value <- Numerics.norm_deg (ps.(0).longitude -. ps.(1).longitude);
    s.rate <- ps.(0).longitude_speed -. ps.(1).longitude_speed
  | None ->
    let p = position ~speed:true ~nutation a t in
    s.value <- Numerics.norm_deg (p.longitude -. fixed);
    s.rate <- p.longitude_speed

let signs = Array.init 12 (fun i -> float_of_int (30 * i))

(** Sign ingresses of a body: crossings of 30k. *)
let ingresses b t0 t1 ~nutation =
  Search.crossings ~f:(longitude b ~nutation) ~targets:signs ~periodic:true ~t0 ~t1 ~curvature:(curvature b)
    ~rate_error ~tol

(** Equinoxes and solstices: the Sun's longitude in the true equinox of date at 0, 90, 180, 270. *)
let seasons t0 t1 =
  Search.crossings ~f:(longitude Sun ~nutation:true) ~targets:[| 0.0; 90.0; 180.0; 270.0 |] ~periodic:true ~t0 ~t1
    ~curvature:(curvature Sun) ~rate_error ~tol

(** Lunar phases: λ☾ − λ☉ at the given angles (sorted, distinct, in [0, 360)). *)
let lunar_phases t0 t1 (angles : float array) ~nutation =
  Search.crossings ~f:(difference Moon (Some Sun) 0.0 ~nutation) ~targets:angles ~periodic:true ~t0 ~t1
    ~curvature:(curvature Moon +. curvature Sun) ~rate_error:(2.0 *. rate_error) ~tol

(** Exact aspects: λ_a − λ_b (or λ_a minus a fixed longitude) at the given separations (sorted,
    distinct, in [0, 360); an aspect φ is the pair φ, 360 − φ) ([Spec.Events.difference_bound]). *)
let aspects a (b : body option) fixed t0 t1 (targets : float array) ~nutation =
  let m = curvature a +. (match b with Some b -> curvature b | None -> 0.0) in
  Search.crossings ~f:(difference a b fixed ~nutation) ~targets ~periodic:true ~t0 ~t1 ~curvature:m
    ~rate_error:(2.0 *. rate_error) ~tol

(** Stations: sign changes of the longitude's rate (Spec.Search.station_kind): direction −1 a
    retrograde station (a maximum of λ), +1 a direct one. *)
let stations b t0 t1 ~nutation =
  let step = station_step b in
  if Float.is_nan step then invalid_arg "Events.stations: this body has no stations"
  else Search.extrema ~f:(longitude b ~nutation) ~periodic:true ~t0 ~t1 ~step ~tol

let ptolemaic = [| 0.0; 60.0; 90.0; 120.0; 180.0; 240.0; 270.0; 300.0 |]

type void = {
  v_start : float;
  v_end : float;
  v_sign : int;
  v_body : int;  (** index in Ephemeris.bodies of the last aspect's partner, −1 if none *)
  v_angle : float;  (** the last aspect's separation (0–180°) *)
  v_time : float;  (** the last aspect's time, NaN if none *)
}

(** Void-of-course Moon: from its last exact Ptolemaic aspect (0, 60, 90, 120, 180°) to one of
    [partners] within a sign until its next ingress; with no aspect the whole stay is void.
    Void periods [start, end] overlapping [t0, t1] (unclipped). The Moon stays under three days in a sign, so a
    four-day margin brackets every stay. *)
let void_of_course t0 t1 (partners : body array) ~nutation =
  let ing = ingresses Moon (t0 -. 4.0) (t1 +. 4.0) ~nutation in
  let n = Array.length ing.times in
  let out = ref [] in
  for i = 0 to n - 2 do
    let a = ing.times.(i) and b = ing.times.(i + 1) in
    if b >= t0 && a <= t1 then begin
      let last = ref (Float.nan, -1, 0.0) in
      Array.iter (fun p ->
        if p <> Moon then begin
          let ev = aspects Moon (Some p) 0.0 a b ptolemaic ~nutation in
          Array.iteri (fun k t ->
            let (lt, _, _) = !last in
            if Float.is_nan lt || t > lt then begin
              let sep = ptolemaic.(ev.targets.(k)) in
              let pi = ref (-1) in
              Array.iteri (fun j x -> if x = p then pi := j) bodies;
              last := (t, !pi, (if sep > 180.0 then 360.0 -. sep else sep))
            end) ev.times
        end) partners;
      let (lt, pb, ang) = !last in
      let start = if Float.is_nan lt then a else lt in
      if start <= t1 then
        out := { v_start = start; v_end = b; v_sign = ing.targets.(i); v_body = pb; v_angle = ang; v_time = lt } :: !out
    end
  done;
  Array.of_list (List.rev !out)

type moon_phase = {
  m_elongation : float; [@mel.as "elongation"]
  m_phase_angle : float; [@mel.as "phaseAngle"]
  m_illumination : float; [@mel.as "illumination"]
}

(** The Moon's phase: λ☾ − λ☉ in [0, 360) (the lunation's own clock, observer-independent up to
    parallax in longitude when [observer] is given), the phase angle and the illuminated fraction
    ([Spec.Observe.illuminated_bounds]). *)
let moon_phase ?observer jd =
  let c = Observe.phase_core observer Moon jd in
  { m_elongation = c.(2); m_phase_angle = c.(1); m_illumination = (1.0 +. Float.cos (c.(1) *. Numerics.deg_to_rad)) /. 2.0 }

(* JS-facing entry points (bodies by index in Ephemeris.bodies) *)
let body i = Array.unsafe_get bodies i
let ingresses_at (i : int) t0 t1 nutation = ingresses (body i) t0 t1 ~nutation
let stations_at (i : int) t0 t1 nutation = stations (body i) t0 t1 ~nutation
let seasons_at t0 t1 = seasons t0 t1
let lunar_phases_at t0 t1 angles nutation = lunar_phases t0 t1 angles ~nutation
let aspects_at (i : int) (j : int) fixed t0 t1 targets nutation =
  aspects (body i) (if j < 0 then None else Some (body j)) fixed t0 t1 targets ~nutation
let void_at t0 t1 (partners : int array) nutation = void_of_course t0 t1 (Array.map body partners) ~nutation
let to_ut jd = Delta_t.to_ut jd
let moon_phase_at jd has lat lon elev = moon_phase ?observer:(Observe.opt has lat lon elev) jd
