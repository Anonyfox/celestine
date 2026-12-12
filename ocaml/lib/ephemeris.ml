type position = Observation.position = {
  longitude : float;
  latitude : float;
  distance : float;
  longitude_speed : float; [@mel.as "longitudeSpeed"]
  is_retrograde : bool; [@mel.as "isRetrograde"]
}

let get_sun_position ?(include_speed = true) ?(include_nutation = false) tt =
  Sun_model.position ~include_speed ~include_nutation tt

let get_mercury_position ?include_speed ?include_nutation tt =
  Mercury_model.position (Observation.at_tt ?include_speed ?include_nutation tt)

type body = Body_catalog.body

let model_boundaries (_ : body) = None

(* Joint geometric VSOP87-to-DE440 alignment of the two gas giants.
   A rotation about the ecliptic pole leaves latitude, range and their
   mutual angles invariant. Hold the correction fixed outside its audit span. *)
let align_giant jd include_speed (p : position) =
  let t = Time.to_julian_centuries jd in
  let delta =
    (-0.20738301 -. (0.1711276 *. if t < -2. then -2. else if t > 2. then 2. else t)) /. 3600.
  in
  let speed =
    p.longitude_speed
    -. if include_speed && abs_float t < 2. then 0.1711276 /. (3600. *. 36525.) else 0.
  in
  {
    p with
    longitude = Angular_geometry.wrap (p.longitude +. delta);
    longitude_speed = speed;
    is_retrograde = speed < 0.;
  }

let evaluate earth barycentric_earth sun ~include_speed ~include_nutation tt body =
  let jd = (tt : Time.tt :> float) in
  let point f south = Lunar_points.position f ~south ~include_speed ~include_nutation jd in
  let minor extensions series =
    let trajectory = Small_body_orbit.trajectory extensions series jd in
    Minor_planet.apparent_position trajectory (earth () [@u])
  in
  match body with
  | `Sun -> Sun_model.position ~include_speed ~include_nutation tt
  | `Mercury -> Mercury_model.position (earth () [@u])
  | `Moon -> Moon_model.position ~include_speed ~include_nutation jd
  | `Pluto -> Pluto_model.position (earth () [@u])
  | `Venus | `Mars ->
      Barycentric.position ~include_speed ~include_nutation jd (barycentric_earth () [@u])
        (if body = `Venus then Venus_series.orders else Mars_series.orders)
  | `Jupiter ->
      Barycentric.fitted_position ~sun Giant_model.jupiter ~include_speed ~include_nutation jd
        barycentric_earth (fun[@u] () ->
          align_giant jd include_speed (Jupiter_model.position (earth () [@u])))
  | `Saturn ->
      Barycentric.fitted_position ~sun Giant_model.saturn ~include_speed ~include_nutation jd
        barycentric_earth (fun[@u] () ->
          align_giant jd include_speed
            (Barycentric.position ~sun ~include_speed ~include_nutation jd
               (barycentric_earth () [@u]) Saturn_series.orders))
  | `Uranus -> Vsop_planet.packed_position Uranus_series.orders (earth () [@u])
  | `Neptune ->
      Neptune_model.position ~include_speed ~include_nutation jd barycentric_earth
        (fun[@u] () -> Vsop_planet.packed_position Neptune_series.orders (earth () [@u]))
  | `Chiron -> minor Small_body_extensions.chiron Small_body_series.chiron
  | `Ceres -> minor Small_body_extensions.ceres Small_body_series.ceres
  | `Pallas -> minor Small_body_extensions.pallas Small_body_series.pallas
  | `Juno -> minor Small_body_extensions.juno Small_body_series.juno
  | `Vesta -> minor Small_body_extensions.vesta Small_body_series.vesta
  | `NorthNode -> point Lunar_arguments.mean_node false
  | `SouthNode -> point Lunar_arguments.mean_node true
  | `TrueNorthNode -> point Lunar_points.true_node false
  | `TrueSouthNode -> point Lunar_points.true_node true
  | `Lilith -> point Lunar_arguments.mean_apogee false
  | `TrueLilith -> point Lunar_points.true_apogee false

(* Pure, epoch-local sharing. The solar displacement for light bending
   is common to both giants, including the Saturn transition region. *)
let once compute =
  let cached = ref None in
  fun[@u] () ->
    match !cached with
    | Some value -> value
    | None ->
        let value = (compute () [@u]) in
        cached := Some value;
        value

let positions_at ?(include_speed = true) ?(include_nutation = false) tt =
  let jd = Time.jd_of_tt tt in
  let earth = once (fun[@u] () -> Observation.at_tt ~include_speed ~include_nutation tt) in
  let barycentric_earth =
    once (fun[@u] () ->
        Barycentric.state ~acceleration:include_speed Barycentric_earth_series.orders jd)
  in
  let sun = once (fun[@u] () -> Barycentric.solar_state jd) in
  fun body -> evaluate earth barycentric_earth sun ~include_speed ~include_nutation tt body

let get_position ?(include_speed = true) ?(include_nutation = false) body tt =
  (* Avoid setting up three caches for a standalone query. *)
  evaluate
    (fun[@u] () -> Observation.at_tt ~include_speed ~include_nutation tt)
    (fun[@u] () ->
      Barycentric.state ~acceleration:include_speed Barycentric_earth_series.orders
        (Time.jd_of_tt tt))
    (fun[@u] () -> Barycentric.solar_state (Time.jd_of_tt tt))
    ~include_speed ~include_nutation tt body

let get_all_positions ?include_speed ?include_nutation bodies tt =
  Array.map (positions_at ?include_speed ?include_nutation tt) bodies

type epoch = body -> position

let at_tt = positions_at
let position_at epoch body = epoch body
let sun_at epoch = epoch `Sun
let mercury_at epoch = epoch `Mercury

module Frames = Frames

let check_physical = function
  | `NorthNode | `SouthNode | `TrueNorthNode | `TrueSouthNode | `Lilith | `TrueLilith ->
      invalid_arg "observer parallax requires a physical body distance"
  | _ -> ()

let horizontal_body site at body =
  check_physical body;
  Frames.horizontal site (at body)

let observer_at (instant : Time.instant) observer =
  horizontal_body
    (Frames.site_at instant.ut instant.tt observer)
    (positions_at ~include_speed:false ~include_nutation:true instant.tt)

let observe body tt observer =
  horizontal_body (Frames.site tt observer)
    (positions_at ~include_speed:false ~include_nutation:true tt)
    body

type horizon = [ `Altitude of float | `Sunrise | `Moonrise | `Civil | `Nautical | `Astronomical ]

let measure_at projection body observer =
  check_physical body;
  let site = Frames.prepare_site observer in
  fun tt ->
    projection
      (site (Time.to_ut tt) tt)
      (get_position ~include_speed:false ~include_nutation:true body tt)

let horizon_altitude body horizon =
  let fixed x _distance = x in
  let limb radius distance =
    (-34. /. 60.) -. (Frames.angular_radius radius distance /. Angular_geometry.radians)
  in
  match (body, horizon) with
  | _, `Altitude x when abs_float x <= 90. -> fixed x
  | `Sun, `Sunrise -> limb 695700.
  | `Moon, `Moonrise -> limb 1737.4
  | `Sun, `Civil -> fixed (-6.)
  | `Sun, `Nautical -> fixed (-12.)
  | `Sun, `Astronomical -> fixed (-18.)
  | _ -> invalid_arg "invalid body or horizon convention"

let hour_angle_at = measure_at Frames.hour_angle

let altitude_residual_at body observer horizon =
  measure_at (Frames.altitude_residual (horizon_altitude body horizon)) body observer

type phase = {
  elongation : float;
  phase_angle : float; [@mel.as "phaseAngle"]
  illumination : float;
  waxing : bool;
}

let phase_of_positions (m : position) (s : position) =
  let elongation = Angular_geometry.wrap (m.longitude -. s.longitude) in
  let open Angular_geometry in
  let b = m.latitude *. radians and bs = s.latitude *. radians in
  let cosine =
    Angular_geometry.clamp_unit
      ((sin b *. sin bs) +. (cos b *. cos bs *. cos (elongation *. radians)))
  in
  let angle =
    atan2 (s.distance *. sqrt (1. -. (cosine *. cosine))) (m.distance -. (s.distance *. cosine))
  in
  {
    elongation;
    phase_angle = angle /. radians;
    illumination = (1. +. cos angle) *. 0.5;
    waxing = elongation < 180.;
  }

let moon_phase tt =
  let at = positions_at ~include_speed:false tt in
  phase_of_positions (at `Moon) (at `Sun)

module Lunar_orbit = Lunar_orbit

let body_name = Body_catalog.body_name

type pair_geometry = { separation : float; first_distance : float; second_distance : float }

let pair_result (a, first_distance) (b, second_distance) =
  {
    separation = Frames.separation a b /. Angular_geometry.radians;
    first_distance;
    second_distance;
  }

let local_pair observer first second =
  check_physical first;
  check_physical second;
  let site = Frames.prepare_site observer in
  fun tt ->
    let project = Frames.direction (site (Time.to_ut tt) tt) in
    let at = positions_at ~include_speed:false ~include_nutation:true tt in
    pair_result (project (at first)) (project (at second))

let pair_geometry ?observer first second =
  match observer with
  | Some site -> local_pair site first second
  | None ->
      check_physical first;
      check_physical second;
      let project (p : position) =
        ( Frames.spherical_vector
            (p.longitude *. Angular_geometry.radians)
            (p.latitude *. Angular_geometry.radians)
            p.distance,
          p.distance )
      in
      fun tt ->
        let at = positions_at ~include_speed:false tt in
        pair_result (project (at first)) (project (at second))

let angular_separation ?observer first second tt =
  (* Celestine.finite_magnitude. Spell out the unordered case: Melange
     may lower the negation of a strict comparison to a non-strict one. *)
  let jd = Time.jd_of_tt tt in
  if jd <> jd || abs_float jd = infinity then invalid_arg "invalid TT instant";
  (pair_geometry ?observer first second tt).separation

let radius_km = function
  | `Sun -> 695700.
  | `Moon -> 1737.4
  | `Mercury -> 2439.4
  | `Venus -> 6051.8
  | `Mars -> 3389.5
  | `Jupiter -> 69911.
  | `Saturn -> 58232.
  | `Uranus -> 25362.
  | `Neptune -> 24622.
  | `Pluto -> 1188.3
  | `Ceres -> 469.7
  | `Pallas -> 256.5
  | `Juno -> 123.298
  | `Vesta -> 261.385
  | `Chiron -> 83.
  | _ -> invalid_arg "disk radius requires a physical body"

let disk_radius body distance =
  Frames.angular_radius (radius_km body) distance /. Angular_geometry.radians
