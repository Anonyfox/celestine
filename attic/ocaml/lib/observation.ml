open Vsop
open Angular_geometry

type position = Position.t = {
  longitude : float;
  latitude : float;
  distance : float;
  longitude_speed : float; [@mel.as "longitudeSpeed"]
  is_retrograde : bool; [@mel.as "isRetrograde"]
}

type sample = { jd : float; centuries : float; earth : spherical; nutation : float }
type epoch = { first : sample; last : sample option }

let light_days_per_au = 0.0057755183
let step = 0.001

let at_tt ?(include_speed = true) ?(include_nutation = false) tt =
  let jd = (tt : Time.tt :> float) in
  let t = tau jd in
  let open Earth_series in
  let eval terms = Harmonics.series ~full:include_speed ~leading:0 ~mean:0. terms t in
  let lon, dl = eval longitude and lat, db = eval latitude and r, dr = eval radius in
  let sample day =
    let dt = day -. jd and centuries = Time.to_julian_centuries day in
    {
      jd = day;
      centuries;
      earth = { lon = lon +. (dt *. dl); lat = lat +. (dt *. db); r = r +. (dt *. dr) };
      nutation = (if include_nutation then Nutation.longitude centuries else 0.);
    }
  in
  {
    first = sample (if include_speed then jd -. step else jd);
    last = (if include_speed then Some (sample (jd +. step)) else None);
  }

(* First-order annual aberration, in the mean ecliptic/equinox of date. *)
let apparent sample sun l b distance =
  let t = sample.centuries in
  let e = 0.016708634 -. (t *. (0.000042037 +. (t *. 0.0000001267))) in
  let peri = ((102.93735 +. (t *. (1.71946 +. (t *. 0.00046)))) *. radians) -. l in
  let k =
    0.0056932
    (* 20.49552 arcseconds in degrees *)
  in
  ( (l /. radians) +. (k *. ((e *. cos peri) -. cos sun) /. cos b) +. sample.nutation,
    (b /. radians) -. (k *. sin b *. (sin sun -. (e *. sin peri))),
    distance )

(* Apparent samples are longitude and latitude in degrees and distance in AU. *)
let observed_position longitude latitude distance longitude_speed =
  {
    longitude = Angular_geometry.wrap longitude;
    latitude;
    distance;
    longitude_speed;
    is_retrograde = longitude_speed < 0.;
  }

let observed position epoch =
  let l, b, r = (position epoch.first [@u]) in
  match epoch.last with
  | None -> observed_position l b r 0.
  | Some last ->
      let l2, b2, r2 = (position last [@u]) in
      let delta = Angular_geometry.short_arc (l2 -. l) in
      observed_position
        (l +. (delta *. 0.5))
        ((b +. b2) *. 0.5)
        ((r +. r2) *. 0.5)
        (delta /. (2. *. step))

(* The light-time estimate uses only the geocentric distance. Both callers
   share the Cartesian displacement without evaluating unused inverse trig. *)
let cartesian p = Frames.spherical_vector p.lon p.lat p.r
let displacement target earth = Frames.sub (cartesian target) earth

let apparent_relative sample earth target =
  let v = displacement target earth in
  let r = Frames.norm v and lon = atan2 v.y v.x in
  apparent sample (sample.earth.lon +. Angular_geometry.pi -. lon) lon (asin (v.z /. r)) r

let light_time target earth = light_days_per_au *. Frames.norm (displacement target earth)
