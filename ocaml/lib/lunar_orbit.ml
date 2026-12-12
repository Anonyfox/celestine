type elements = { ascending_node : float; [@mel.as "ascendingNode"] apogee : float }
(** Instantaneous orbital plane and eccentricity of the geocentric Moon. The gravitational
    parameter includes both the Earth and Moon masses. Work in km and seconds. Longitude is in
    the mean ecliptic of date. *)

let elements tt =
  let jd = Time.jd_of_tt tt in
  let cart t =
    let p = Moon_model.geometric ~include_speed:false ~include_nutation:false t in
    let l = p.longitude *. Angular_geometry.radians
    and b = p.latitude *. Angular_geometry.radians
    and r = p.distance *. Frames.au_km in
    Frames.spherical_vector l b r
  in
  let center = cart jd and before = cart (jd -. 0.001) and after = cart (jd +. 0.001) in
  let x = center.x and y = center.y and z = center.z in
  let delta = Frames.sub after before in
  let dt = (jd +. 0.001 -. (jd -. 0.001)) *. 86400. in
  (* Remove the rotation of the coordinate axes before constructing orbital
     angular momentum and eccentricity from the inertial relative velocity. *)
  let w = Precession.frame_rate (Time.to_julian_centuries jd) in
  let vx = (delta.x /. dt) -. ((w.y *. z) -. (w.z *. y))
  and vy = (delta.y /. dt) -. ((w.z *. x) -. (w.x *. z))
  and vz = (delta.z /. dt) -. ((w.x *. y) -. (w.y *. x)) in
  let hx = (y *. vz) -. (z *. vy)
  and hy = (z *. vx) -. (x *. vz)
  and hz = (x *. vy) -. (y *. vx) in
  let r = Frames.norm center and mu = 403503.2355 in
  let ex = (((vy *. hz) -. (vz *. hy)) /. mu) -. (x /. r)
  and ey = (((vz *. hx) -. (vx *. hz)) /. mu) -. (y /. r) in
  let angle y x = Angular_geometry.wrap (atan2 y x /. Angular_geometry.radians) in
  { ascending_node = angle hx (-.hy); apogee = angle (-.ey) (-.ex) }
