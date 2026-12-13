(* Observation: equatorial, topocentric and horizontal places, phase, separation and disks.
   Spec: formal/Spec/Observe.lean (Spec.Observe). Inputs: apparent geocentric positions of
   Spec.Ephemeris / Spec.Moon (true equinox of date), sidereal time and obliquity of Spec.Frames
   (nutation from the ephemeris data), ΔT of Spec.Time. Time in: UT1 Julian Date (the observer's
   clock); the bodies are evaluated at TT = UT1 + ΔT, the Earth's rotation at UT1. *)

module I = Celestine_inputs.Observation

let deg = Float.pi /. 180.0

type observer = { latitude : float; longitude : float; elevation : float }
(** Geodetic latitude and east longitude in degrees, height above the WGS84 ellipsoid in metres. *)

(** A site at an instant: the local apparent sidereal angle, the observer's position (AU) and
    velocity (AU/day) in the true equator and equinox of date, the geodetic latitude, the true
    obliquity (radians), and the TT Julian Date for the bodies. *)
type site = {
  tt : float;
  theta : float;
  sphi : float;
  cphi : float;
  o : float array;
  eps : float;
}

let au_km = I.au_m /. 1000.0

(** A site from a TT Julian Date (for the bodies) and the local apparent sidereal angle θ (radians,
    the Earth's rotation): the observer on the WGS84 ellipsoid rotated by θ, its rotational
    velocity ω × o, and the true obliquity ε_A + Δε. *)
let site_of tt theta (n : float array) eps_a (ob : observer) =
  let phi = ob.latitude *. deg in
  let sphi = Float.sin phi and cphi = Float.cos phi in
  let f = 1.0 /. I.wgs84_inverse_flattening in
  let e2 = f *. (2.0 -. f) in
  let nr = I.wgs84_a_m /. Float.sqrt (1.0 -. (e2 *. sphi *. sphi)) in
  let rxy = (nr +. ob.elevation) *. cphi /. I.au_m and rz = ((nr *. (1.0 -. e2)) +. ob.elevation) *. sphi /. I.au_m in
  let ct = Float.cos theta and st = Float.sin theta in
  let w = I.earth_rotation_rad_s *. 86400.0 in
  let o = [| rxy *. ct; rxy *. st; rz; -.w *. rxy *. st; w *. rxy *. ct; 0.0 |] in
  { tt; theta; sphi; cphi; o; eps = (eps_a +. n.(1)) *. deg }

let site_with ~tt ~theta (ob : observer) =
  site_of tt theta (Ephemeris.nutation_at tt) (Frames.mean_obliquity_t (Ephemeris.centuries tt)) ob

(** Local apparent sidereal angle (radians) at a UT1 Julian Date and east longitude (degrees):
    GAST = GMST + Δψ cos ε_A (Spec.Frames), with Δψ at TT. *)
let sidereal_angle jd_ut tt east =
  let n = Ephemeris.nutation_at tt in
  let eps_a = Frames.mean_obliquity_t (Ephemeris.centuries tt) in
  (Frames.gmst jd_ut +. (n.(0) *. Float.cos (eps_a *. deg)) +. east) *. deg

(** Prepare an observer at a UT1 Julian Date: the bodies at TT = UT1 + ΔT (Spec.Time), the Earth's
    rotation at UT1. *)
let site jd_ut (ob : observer) =
  let tt = Delta_t.to_tt jd_ut in
  let n = Ephemeris.nutation_at tt in
  let eps_a = Frames.mean_obliquity_t (Ephemeris.centuries tt) in
  let theta = (Frames.gmst jd_ut +. (n.(0) *. Float.cos (eps_a *. deg)) +. ob.longitude) *. deg in
  site_of tt theta n eps_a ob

(** Geocentric equatorial vector (AU, true equator and equinox of date) of an apparent ecliptic
    position of date: rotation about x by the obliquity (lengths preserved). *)
let equatorial eps (p : Ephemeris.position) =
  let l = p.longitude *. deg and b = p.latitude *. deg in
  let x = Float.cos b *. Float.cos l and y = Float.cos b *. Float.sin l and z = Float.sin b in
  let ce = Float.cos eps and se = Float.sin eps in
  [| p.distance *. x; p.distance *. ((y *. ce) -. (z *. se)); p.distance *. ((y *. se) +. (z *. ce)) |]

(** Topocentric apparent direction (AU, unnormalised) and geometric range: parallax (minus the
    observer) and diurnal aberration (+ |d| v_obs / c, first order). *)
let topocentric s g =
  let dx = g.(0) -. s.o.(0) and dy = g.(1) -. s.o.(1) and dz = g.(2) -. s.o.(2) in
  let r = Float.sqrt ((dx *. dx) +. (dy *. dy) +. (dz *. dz)) in
  let k = r /. Ephemeris.c_au_day in
  ([| dx +. (k *. s.o.(3)); dy +. (k *. s.o.(4)); dz +. (k *. s.o.(5)) |], r)

type place = {
  right_ascension : float; [@mel.as "rightAscension"]
  declination : float;
  azimuth : float;
  altitude : float;
  hour_angle : float; [@mel.as "hourAngle"]
  distance : float;
}
(** Topocentric apparent right ascension and declination (degrees, true equator and equinox of
    date), airless geometric altitude, azimuth north through east, west-positive hour angle in
    [−180, 180] (degrees), and the geometric topocentric range (AU). *)

(** Horizontal place of an apparent geocentric position for a prepared site: altitude asin(d̂·up),
    azimuth atan2(d·east, d·north) in the geodetic east–north–up basis
    ([Spec.Observe.local_basis], [altitude_formula]). *)
let place s (p : Ephemeris.position) =
  let (d, r) = topocentric s (equatorial s.eps p) in
  let x = d.(0) and y = d.(1) and z = d.(2) in
  let ct = Float.cos s.theta and st = Float.sin s.theta in
  let up = (s.cphi *. ((x *. ct) +. (y *. st))) +. (s.sphi *. z) in
  let east = (y *. ct) -. (x *. st) in
  let north = (s.cphi *. z) -. (s.sphi *. ((x *. ct) +. (y *. st))) in
  let rho = Float.sqrt ((x *. x) +. (y *. y)) in
  let ra = Numerics.norm_deg (Float.atan2 y x /. deg) in
  let ha = Numerics.norm_deg ((s.theta /. deg) -. ra) in
  { right_ascension = ra; declination = Float.atan2 z rho /. deg;
    azimuth = Numerics.norm_deg (Float.atan2 east north /. deg);
    altitude = Float.atan2 up (Float.sqrt ((east *. east) +. (north *. north))) /. deg;
    hour_angle = (if ha > 180.0 then ha -. 360.0 else ha); distance = r }

(** Apparent geocentric position of date (true equinox) at the site's TT. *)
let apparent s b = Ephemeris.position ~speed:false ~nutation:true b s.tt

(** Topocentric place of a body for an observer at a UT1 Julian Date. *)
let observe b jd_ut ob = let s = site jd_ut ob in place s (apparent s b)

(** Angle between two vectors (degrees), atan2(|u × v|, u · v) ([Spec.Observe.lagrange]). *)
let angle (u : float array) (v : float array) =
  let cx = (u.(1) *. v.(2)) -. (u.(2) *. v.(1)) and cy = (u.(2) *. v.(0)) -. (u.(0) *. v.(2))
  and cz = (u.(0) *. v.(1)) -. (u.(1) *. v.(0)) in
  Float.atan2 (Float.sqrt ((cx *. cx) +. (cy *. cy) +. (cz *. cz))) ((u.(0) *. v.(0)) +. (u.(1) *. v.(1)) +. (u.(2) *. v.(2))) /. deg

(* observer-centred vectors: geocentric, or topocentric for an observer *)
let vector s ob p = match ob with None -> equatorial s.eps p | Some _ -> fst (topocentric s (equatorial s.eps p))

(** Apparent angular separation (degrees) of two bodies at a UT1 Julian Date, geocentric or
    for an observer. *)
let separation ?observer a b jd_ut =
  let ob = Option.value observer ~default:{ latitude = 0.0; longitude = 0.0; elevation = 0.0 } in
  let s = site jd_ut ob in
  let ps = Ephemeris.positions ~speed:false ~nutation:true [| a; b |] s.tt in
  angle (vector s observer ps.(0)) (vector s observer ps.(1))

type phase = {
  elongation : float;
  phase_angle : float; [@mel.as "phaseAngle"]
  illumination : float;
  waxing : bool;
}
(** Elongation from the Sun and phase angle (degrees), illuminated fraction in [0, 1]
    ([Spec.Observe.illuminated_bounds]), and whether the elongation is increasing eastward. *)

(** Phase of a body at a UT1 Julian Date, geocentric or for an observer: the phase angle is the
    angle at the body between the Sun and the observer. *)
let phase ?observer b jd_ut =
  let ob = Option.value observer ~default:{ latitude = 0.0; longitude = 0.0; elevation = 0.0 } in
  let s = site jd_ut ob in
  let ps = Ephemeris.positions ~speed:false ~nutation:true [| b; Ephemeris.Sun |] s.tt in
  let t = vector s observer ps.(0) and sun = vector s observer ps.(1) in
  let i = angle [| sun.(0) -. t.(0); sun.(1) -. t.(1); sun.(2) -. t.(2) |] [| -.t.(0); -.t.(1); -.t.(2) |] in
  let east = Numerics.norm_deg (ps.(0).longitude -. ps.(1).longitude) in
  { elongation = angle t sun; phase_angle = i; illumination = (1.0 +. Float.cos (i *. deg)) /. 2.0; waxing = east < 180.0 }

(** Mean or equatorial radius (km) of a body with a disk. *)
let radius_km = function
  | Ephemeris.Sun -> Some I.radius_sun_km | Moon -> Some I.radius_moon_km | Mercury -> Some I.radius_mercury_km
  | Venus -> Some I.radius_venus_km | Mars -> Some I.radius_mars_km | Jupiter -> Some I.radius_jupiter_km
  | Saturn -> Some I.radius_saturn_km | Uranus -> Some I.radius_uranus_km | Neptune -> Some I.radius_neptune_km
  | Pluto -> Some I.radius_pluto_km | _ -> None

(** Apparent semidiameter (degrees) of a sphere of radius [km] at [au] AU: asin(R/d). *)
let semidiameter km au = Float.asin (km /. (au *. au_km)) /. deg

(** Apparent semidiameter (degrees) of a body at a UT1 Julian Date, geocentric or for an observer
    (NaN for bodies without a disk). *)
let disk_radius ?observer b jd_ut =
  match radius_km b with
  | None -> Float.nan
  | Some km ->
    let ob = Option.value observer ~default:{ latitude = 0.0; longitude = 0.0; elevation = 0.0 } in
    let s = site jd_ut ob in
    let p = apparent s b in
    let d = match observer with None -> p.distance | Some _ -> snd (topocentric s (equatorial s.eps p)) in
    semidiameter km d

type horizon = Altitude of float | Sunrise | Moonrise | Civil | Nautical | Astronomical

(** Geometric centre altitude (degrees) that marks a horizon event at topocentric distance [au]:
    rise and set of the upper limb with 34′ of standard refraction (Sun, Moon), the twilights of the
    Sun's centre at −6°, −12°, −18°, or a given altitude. *)
let horizon_altitude b h au =
  let limb () = match radius_km b with Some km -> semidiameter km au | None -> 0.0 in
  match h with
  | Altitude a -> a
  | Sunrise | Moonrise -> -.((34.0 /. 60.0) +. limb ())
  | Civil -> -6.0
  | Nautical -> -12.0
  | Astronomical -> -18.0

(* JS-facing entry points (plain positional arguments; bodies by index in Ephemeris.bodies) *)
let body i = Array.unsafe_get Ephemeris.bodies i
let observer_of lat lon elev = { latitude = lat; longitude = lon; elevation = elev }
let observe_at (i : int) jd_ut lat lon elev = observe (body i) jd_ut (observer_of lat lon elev)
let opt has lat lon elev = if has then Some (observer_of lat lon elev) else None
let phase_at (i : int) jd_ut has lat lon elev = phase ?observer:(opt has lat lon elev) (body i) jd_ut
let separation_at (i : int) (j : int) jd_ut has lat lon elev = separation ?observer:(opt has lat lon elev) (body i) (body j) jd_ut
let disk_radius_at (i : int) jd_ut has lat lon elev = disk_radius ?observer:(opt has lat lon elev) (body i) jd_ut
(* horizons: 0 sunrise, 1 moonrise, 2 civil, 3 nautical, 4 astronomical, 5 a given altitude *)
let horizon_altitude_at (i : int) (k : int) value au =
  let h = match k with 0 -> Sunrise | 1 -> Moonrise | 2 -> Civil | 3 -> Nautical | 4 -> Astronomical | _ -> Altitude value in
  horizon_altitude (body i) h au
