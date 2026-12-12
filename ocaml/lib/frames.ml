open Angular_geometry

type vector = { x : float; y : float; z : float }
type observer = { latitude : float; longitude : float; elevation : float }

type horizontal = {
  vector : vector;
  distance : float;
  altitude : float;
  azimuth : float;
  hour_angle : float; [@mel.as "hourAngle"]
}

type site = {
  origin : vector;
  sin_lat : float;
  cos_lat : float;
  sin_theta : float;
  cos_theta : float;
  epsilon : float;
  beta : float;
}

let spherical_vector lon lat r =
  let xy = r *. cos lat in
  { x = xy *. cos lon; y = xy *. sin lon; z = r *. sin lat }

let sub a b = { x = a.x -. b.x; y = a.y -. b.y; z = a.z -. b.z }
let dot a b = (a.x *. b.x) +. (a.y *. b.y) +. (a.z *. b.z)
let norm { x; y; z } = sqrt ((x *. x) +. (y *. y) +. (z *. z))
let au_km = 149597870.7
let earth_radius_km = 6378.137
let centuries tt = Time.to_julian_centuries (Time.jd_of_tt tt)

let mean_obliquity tt =
  let t = centuries tt in
  (84381.448 +. (t *. (-46.815 +. (t *. (-0.00059 +. (t *. 0.001813)))))) /. 3600.

let nutation_longitude tt = Nutation.longitude (centuries tt)

let true_obliquity tt =
  let t = centuries tt in
  (* Dominant luni-solar nutation in obliquity, IAU 2000B amplitudes
     in arcseconds. Retain the same mean ecliptic as the position frame. *)
  let node = (125.044555 -. 1934.136261 *. t) *. radians
  and f = (93.272091 +. 483202.017523 *. t) *. radians
  and d = (297.850195 +. 445267.111446 *. t) *. radians
  and m = (357.529109 +. 35999.050290 *. t) *. radians in
  let ff = 2. *. (f +. node) in
  let a = ff -. 2. *. d in
  mean_obliquity tt +. ((9.2052331 +. 0.0009086 *. t) *. cos node
    +. 0.5730336 *. cos a +. 0.0978459 *. cos ff -. 0.0897492 *. cos (2. *. node)
    +. 0.0073871 *. cos m +. 0.0224386 *. cos (a +. m)
    +. 0.0200728 *. cos (ff -. node) -. 0.0095929 *. cos (a -. m)
    -. 0.0068982 *. cos (a -. node)) /. 3600.

let equatorial epsilon (p : Position.t) =
  let l = p.longitude *. radians and b = p.latitude *. radians and e = epsilon *. radians in
  let v = spherical_vector l b p.distance in
  (* EphemerisFrames.obliquity_norm and rotation_component. *)
  let c = cos e and s = sin e in
  { x = v.x; y = (v.y *. c) -. (v.z *. s); z = (v.y *. s) +. (v.z *. c) }

(* Latitude and the ellipsoidal coordinates stay fixed during a search. *)
let prepare_site { latitude; longitude; elevation } =
  if
    not
      (abs_float latitude <= 90.
      && abs_float longitude <= 180.
      && elevation < infinity
      && elevation > -.earth_radius_km *. 1000.)
  then invalid_arg "invalid geodetic observer";
  let sin_lat = sin (latitude *. radians) and cos_lat = cos (latitude *. radians) in
  let flattening = 1. /. 298.257223563 in
  let e2 = flattening *. (2. -. flattening) in
  let n = earth_radius_km /. sqrt (1. -. (e2 *. sin_lat *. sin_lat))
  and h = elevation /. 1000. in
  let radius = (n +. h) *. cos_lat /. au_km
  and z = ((n *. (1. -. e2)) +. h) *. sin_lat /. au_km in
  let beta = radius *. (au_km *. 7.292115e-5 /. 299792.458) in
  fun ut tt ->
    let epsilon = true_obliquity tt in
    let theta =
      (Time.greenwich_mean_sidereal_time ut
      +. (nutation_longitude tt *. cos (epsilon *. radians))
      +. longitude)
      *. radians
    in
    let sin_theta = sin theta and cos_theta = cos theta in
    {
      origin = { x = radius *. cos_theta; y = radius *. sin_theta; z };
      sin_lat;
      cos_lat;
      sin_theta;
      cos_theta;
      epsilon;
      beta;
    }

let site_at ut tt observer = prepare_site observer ut tt
let site tt observer = site_at (Time.to_ut tt) tt observer

(* The local meridian and east axes span the equatorial plane even at
   the geographic poles. West-positive hour angle is measured in this plane. *)
let topocentric site p = sub (equatorial site.epsilon p) site.origin
let meridian site v = (site.cos_theta *. v.x) +. (site.sin_theta *. v.y)
let east site v = (site.cos_theta *. v.y) -. (site.sin_theta *. v.x)
let north site v m = (site.cos_lat *. v.z) -. (site.sin_lat *. m)

let altitude site v m e n =
  let up = (site.cos_lat *. m) +. (site.sin_lat *. v.z) in
  atan2 up (Float.hypot e n) /. radians

let west_angle m e = atan2 (-.e) m /. radians

(* The site's rotational velocity points east. To first order in v/c,
   aberration adds beta * range to the east component. Its normalization
   cancels from all three angles. Only the public equatorial vector needs it. *)
let apparent_east site v distance = east site v +. (site.beta *. distance)

(* In a shared local basis both vectors undergo the same rotation. The
   direction needs no normalization for atan2(cross magnitude, dot). *)
let direction site p =
  let v = topocentric site p in
  let distance = norm v in
  { x = meridian site v; y = apparent_east site v distance; z = v.z }, distance

let horizontal site p =
  let v = topocentric site p in
  let distance = norm v in
  let m = meridian site v and uncorrected_east = east site v in
  let n = north site v m in
  let shift = site.beta *. distance in
  let e = uncorrected_east +. shift in
  let scale =
    if distance = 0. then 1. else distance /. (distance +. (site.beta *. uncorrected_east))
  in
  let vector =
    {
      x = scale *. (v.x -. (shift *. site.sin_theta));
      y = scale *. (v.y +. (shift *. site.cos_theta));
      z = scale *. v.z;
    }
  in
  {
    vector;
    distance;
    altitude = altitude site v m e n;
    azimuth = wrap (atan2 e n /. radians);
    hour_angle = west_angle m e;
  }

let hour_angle site p =
  let v = topocentric site p in
  west_angle (meridian site v) (apparent_east site v (norm v))

let altitude_residual threshold site p =
  let v = topocentric site p in
  let distance = norm v in
  let m = meridian site v in
  altitude site v m (apparent_east site v distance) (north site v m) -. threshold distance

let cross a b =
  {
    x = a.y *. b.z -. a.z *. b.y;
    y = a.z *. b.x -. a.x *. b.z;
    z = a.x *. b.y -. a.y *. b.x;
  }

(* atan2 retains precision near both coincidence and opposition. *)
let separation a b = atan2 (norm (cross a b)) (dot a b)

let angular_radius radius_km distance_au = asin (radius_km /. au_km /. distance_au)
