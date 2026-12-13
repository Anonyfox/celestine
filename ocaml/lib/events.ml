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

(** Bound on the nutation in longitude's acceleration (°/day²) for longitudes in the true
    equinox: Σ |Aᵢ| ωᵢ² over module 4's 46-term series, 2.27e-5 (Spec.Events.series_accel_bound;
    the amplitude includes the T-term over |T| ≤ 10; the test recomputes the sum). The per-body
    bounds above were measured on the mean-equinox longitudes plus this term where it matters
    (the mean points). *)
let nutation_curvature = 2.3e-5

let curvature_of b ~nutation = curvature b +. (if nutation then nutation_curvature else 0.0)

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
  Search.crossings ~f:(longitude b ~nutation) ~targets:signs ~periodic:true ~t0 ~t1 ~curvature:(curvature_of b ~nutation)
    ~rate_error ~tol

(** Equinoxes and solstices: the Sun's longitude in the true equinox of date at 0, 90, 180, 270. *)
let seasons t0 t1 =
  Search.crossings ~f:(longitude Sun ~nutation:true) ~targets:[| 0.0; 90.0; 180.0; 270.0 |] ~periodic:true ~t0 ~t1
    ~curvature:(curvature_of Sun ~nutation:true) ~rate_error ~tol

(** Lunar phases: λ☾ − λ☉ at the given angles (sorted, distinct, in [0, 360)). *)
let lunar_phases t0 t1 (angles : float array) ~nutation =
  Search.crossings ~f:(difference Moon (Some Sun) 0.0 ~nutation) ~targets:angles ~periodic:true ~t0 ~t1
    ~curvature:(curvature Moon +. curvature Sun) ~rate_error:(2.0 *. rate_error) ~tol

(** Exact aspects: λ_a − λ_b (or λ_a minus a fixed longitude) at the given separations (sorted,
    distinct, in [0, 360); an aspect φ is the pair φ, 360 − φ) ([Spec.Events.difference_bound]). *)
let aspects a (b : body option) fixed t0 t1 (targets : float array) ~nutation =
  (* the nutation cancels in a difference of two longitudes, not against a fixed one *)
  let m = match b with Some b -> curvature a +. curvature b | None -> curvature_of a ~nutation in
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

(* ---- Rise, set, culmination (phase B; Spec.Events.rotation_accel_bound) ---- *)

let w_earth = Celestine_inputs.Observation.earth_rotation_rad_s *. 86400.0
let deg = Float.pi /. 180.0

(** sin(altitude) of the topocentric apparent centre minus sin(h₀), h₀ the horizon's geometric
    centre altitude ([Observe.horizon_altitude]; for the standard horizons it follows the limb,
    h₀ = −(34′ + asin(R/r))). Rate analytic: d/dt (d·u/|d|) with the zenith u rotating at ω,
    and the limb's rate −R ṙ/(r² cos SD). sin(altitude) rather than the altitude: smooth through
    the zenith, |s″| ≤ θ̇² + O(body motion) (Spec.Events.rotation_accel_bound). *)
let horizon_value b (ob : Observe.observer) (h : Observe.horizon) : float -> Search.sample -> unit =
  let km = match h with Observe.Sunrise | Moonrise -> Observe.radius_km b | _ -> None in
  let fixed = match km with None -> Float.sin (Observe.horizon_altitude b h 1.0 *. deg) | Some _ -> 0.0 in
  fun t smp ->
    let st = Observe.site t ob in
    let v = Observe.topocentric_state st b in
    let dx = v.(0) and dy = v.(1) and dz = v.(2) and vx = v.(3) and vy = v.(4) and vz = v.(5) in
    let ct = Float.cos st.theta and sn = Float.sin st.theta in
    let ux = st.cphi *. ct and uy = st.cphi *. sn and uz = st.sphi in
    let n = Float.sqrt ((dx *. dx) +. (dy *. dy) +. (dz *. dz)) in
    let du = (dx *. ux) +. (dy *. uy) +. (dz *. uz) in
    let sa = du /. n in
    let dud = (vx *. ux) +. (vy *. uy) +. (vz *. uz) +. (w_earth *. ((dy *. ux) -. (dx *. uy))) in
    let rate = (dud /. n) -. (sa *. ((dx *. vx) +. (dy *. vy) +. (dz *. vz)) /. (n *. n)) in
    match km with
    | None -> smp.value <- sa -. fixed; smp.rate <- rate
    | Some km ->
      let r = v.(6) in
      let rr = km /. (r *. Observe.au_km) in
      let sd = Float.asin rr in
      let h0 = -.((34.0 /. 60.0 *. deg) +. sd) in
      let rdot = ((dx *. vx) +. (dy *. vy) +. (dz *. vz)) /. n in
      let sd_rate = -.rr *. rdot /. (r *. Float.sqrt (1.0 -. (rr *. rr))) in
      smp.value <- sa -. Float.sin h0;
      smp.rate <- rate +. (Float.cos h0 *. sd_rate)

(** Topocentric hour angle (degrees, west positive) and its rate θ̇ − α̇. *)
let hour_angle_value b (ob : Observe.observer) : float -> Search.sample -> unit =
 fun t smp ->
  let st = Observe.site t ob in
  let v = Observe.topocentric_state st b in
  let dx = v.(0) and dy = v.(1) and vx = v.(3) and vy = v.(4) in
  let ra = Float.atan2 dy dx in
  smp.value <- Numerics.norm_deg ((st.theta -. ra) /. deg);
  smp.rate <- (w_earth -. (((dx *. vy) -. (dy *. vx)) /. ((dx *. dx) +. (dy *. dy)))) /. deg

(** Bound on |s″| (1/day²) for [horizon_value]: the rotation term θ̇² ≈ 39.7 dominates
    (Spec.Events.rotation_accel_bound); every body measures ≤ 39.7 over 1000–3000 at |φ| ≤ 80°, and
    the bound is 1.25× that (the test re-measures it). *)
let horizon_curvature = 50.0

(** Bound on |H″| (°/day²) for [hour_angle_value]: α̈, dominated by the Moon's diurnal parallax
    (measured 41.9); other bodies ≤ 0.6. 1.25× the measured maxima. *)
let hour_angle_curvature = function Moon -> 53.0 | _ -> 0.75

(* Rate errors: θ̇ is the Earth rotation angle's rate (the apparent sidereal rate differs by the
   precession and nutation rates, ≤ 3.3e-6 rad/day measured as 1.9e-4 °/day in H), and the
   frame's own precession and nutation rates (≈ 1e-7 rad/day) are left out of ḋ. *)
let horizon_rate_error = 1e-4
let hour_angle_rate_error = 5e-4

(** Rise (+1) and set (−1) of a body for an observer: the centre crosses the horizon's altitude.
    Circumpolar or never-rising stretches have none. *)
let rise_set b ob h t0 t1 =
  Search.crossings ~f:(horizon_value b ob h) ~targets:[| 0.0 |] ~periodic:false ~t0 ~t1
    ~curvature:horizon_curvature ~rate_error:horizon_rate_error ~tol

(** Upper (target 0) and lower (target 180) culminations: the topocentric hour angle crosses the
    meridian. *)
let culminations b ob t0 t1 =
  Search.crossings ~f:(hour_angle_value b ob) ~targets:[| 0.0; 180.0 |] ~periodic:true ~t0 ~t1
    ~curvature:(hour_angle_curvature b) ~rate_error:hour_angle_rate_error ~tol

(* ---- Ascendant signs and transit passes (phase D) ---- *)

(** Local sidereal time (°) and obliquity (°) at a TT Julian Date for an east longitude: mean
    (GMST at UT1, ε_A) or true (GAST = GMST + Δψ cos ε_A, ε_A + Δε) with the true equinox. *)
let sidereal_frame t east ~nutation =
  let ut = Delta_t.to_ut t in
  let ea = Frames.mean_obliquity_t (Ephemeris.centuries t) in
  if nutation then
    let n = Ephemeris.nutation_at t in
    (Frames.gmst ut +. (n.(0) *. Float.cos (ea *. deg)) +. east, ea +. n.(1))
  else (Frames.gmst ut +. east, ea)

(** Local sidereal time at which the ecliptic point of longitude [lam] rises: θ = α − H with
    H = acos(−tan φ tan δ) (Spec.Events.ascendant_monotone: below the polar circles the
    ascendant's longitude rises monotonically with θ, so each cusp rises once per sidereal day). *)
let rising_sidereal lam eps lat =
  let l = lam *. deg and e = eps *. deg in
  let ra = Float.atan2 (Float.sin l *. Float.cos e) (Float.cos l) and dec = Float.asin (Float.sin l *. Float.sin e) in
  (ra -. Float.acos (-.Float.tan (lat *. deg) *. Float.tan dec)) /. deg

(* sidereal rate per day of TT and bounds for the cusp searches: θ_k drifts with ε and the
   nutation (≪ 1e-4 °/day, ≪ 1e-4 °/day²) *)
let sidereal_rate = 360.98564736629
let cusp_curvature = 1e-4
let cusp_rate_error = 1e-4

(** Times the ascendant enters each sign in [t0, t1] for an observer below the polar circles
    (|φ| < 66°): (times, signs) sorted, and the sign at [t0]. *)
let ascendant_signs t0 t1 lat east ~nutation =
  let all = ref [] in
  for k = 0 to 11 do
    let lam = float_of_int (30 * k) in
    let f t (smp : Search.sample) =
      let (lst, eps) = sidereal_frame t east ~nutation in
      smp.value <- Numerics.norm_deg (lst -. rising_sidereal lam eps lat);
      smp.rate <- sidereal_rate in
    let ev = Search.crossings ~f ~targets:[| 0.0 |] ~periodic:true ~t0 ~t1 ~curvature:cusp_curvature ~rate_error:cusp_rate_error ~tol in
    Array.iter (fun x -> all := (x, k) :: !all) ev.times
  done;
  let sorted = List.sort compare !all in
  let (lst, eps) = sidereal_frame t0 east ~nutation in
  let start = int_of_float (Houses.ascendant lst eps lat /. 30.0) mod 12 in
  (Array.of_list (List.map fst sorted), Array.of_list (List.map snd sorted), start)

type pass = {
  p_enter : float;  (** entering the orb (or [t0]) *)
  p_leave : float;  (** leaving it (or [t1]) *)
  p_exact : float array;  (** exact hits within the pass *)
  p_retrograde : bool;  (** some exact hit in retrograde motion *)
}

(** Orb passes of a body over a fixed longitude [fixed] for one aspect [angle] (0–180°) with
    [orb]: maximal stretches with | |λ − L| − angle | ≤ orb (|·| the separation in [0, 180])
    that contain an exact hit, clipped to [t0, t1]. The boundaries are crossings of λ − L at
    angle ± orb and 360 − angle ± orb, the hits crossings at angle and 360 − angle, all found by
    the certified kernel ([aspects]); membership is constant between consecutive crossings and is
    read once per segment. *)
let transit_passes b fixed angle orb t0 t1 ~nutation =
  let n x = Numerics.norm_deg x in
  let uniq l = List.sort_uniq compare (List.map n l) in
  let bounds = uniq [ angle -. orb; angle +. orb; 360.0 -. angle -. orb; 360.0 -. angle +. orb ] in
  let exacts = uniq [ angle; 360.0 -. angle ] in
  let be = aspects b None fixed t0 t1 (Array.of_list bounds) ~nutation in
  let ee = aspects b None fixed t0 t1 (Array.of_list exacts) ~nutation in
  let deviation t =
    let p = position ~speed:false ~nutation b t in
    let d = n (p.longitude -. fixed) in
    Float.abs ((if d > 180.0 then 360.0 -. d else d) -. angle) in
  let edges = Array.of_list (List.sort_uniq compare ((t0 :: t1 :: Array.to_list be.times))) in
  let hits = ee.times in
  let out = ref [] in
  let cur = ref None in
  let flush () = match !cur with
    | Some (a, z, hs) when hs <> [] ->
      let hs = List.rev hs in
      let retro = List.exists (fun h -> (position ~speed:true ~nutation b h).longitude_speed < 0.0) hs in
      out := { p_enter = a; p_leave = z; p_exact = Array.of_list hs; p_retrograde = retro } :: !out
    | _ -> () in
  for i = 0 to Array.length edges - 2 do
    let a = edges.(i) and z = edges.(i + 1) in
    if z > a then begin
      let inside = deviation (0.5 *. (a +. z)) <= orb in
      let hs = Array.fold_left (fun acc h -> if h >= a && h < z then h :: acc else acc) [] hits in
      if inside then (match !cur with
        | Some (s, _, old) -> cur := Some (s, z, List.rev_append (List.rev hs) old |> List.sort (fun x y -> compare y x))
        | None -> cur := Some (a, z, List.sort (fun x y -> compare y x) hs))
      else (flush (); cur := None)
    end
  done;
  flush ();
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
let horizon_of k value = match k with 0 -> Observe.Sunrise | 2 -> Civil | 3 -> Nautical | 4 -> Astronomical | _ -> Altitude value
let rise_set_at (i : int) lat lon elev (k : int) value t0 t1 = rise_set (body i) (Observe.observer_of lat lon elev) (horizon_of k value) t0 t1
let culminations_at (i : int) lat lon elev t0 t1 = culminations (body i) (Observe.observer_of lat lon elev) t0 t1
let to_tt jd = Delta_t.to_tt jd
let ascendant_signs_at t0 t1 lat east nutation = ascendant_signs t0 t1 lat east ~nutation
let transit_passes_at (i : int) fixed angle orb t0 t1 nutation = transit_passes (body i) fixed angle orb t0 t1 ~nutation
let moon_phase_at jd has lat lon elev = moon_phase ?observer:(Observe.opt has lat lon elev) jd
