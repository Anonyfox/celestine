open Vsop
open Observation

let eccentric_anomaly m e =
  let rec newton current remaining =
    let delta = (m +. (e *. sin current) -. current) /. (1. -. (e *. cos current)) in
    let next = current +. delta in
    if abs_float delta < 1e-12 || remaining = 1 then next else newton next (remaining - 1)
  in
  newton m 20

(* Kepler elements in radians and AU, regardless of which element series supplied them. *)
let from_elements ~a ~e ~inc ~node ~peri ~mean_anomaly =
  let anomaly = eccentric_anomaly mean_anomaly e in
  let c = cos anomaly in
  let x = c -. e and y = sqrt (1. -. (e *. e)) *. sin anomaly in
  let cp = cos peri and sp = sin peri in
  let u = (cp *. x) -. (sp *. y) and v = (sp *. x) +. (cp *. y) and radial = 1. -. (e *. c) in
  { lon = node +. atan2 (cos inc *. v) u; lat = asin (sin inc *. v /. radial); r = a *. radial }

(* Perifocal ellipse projected onto fixed ecliptic J2000 axes. The two
   three-vectors already include a and b; no frame rotation is needed. *)
let conic coefficients days =
  let c = Array.unsafe_get coefficients in
  let e = c 0 in
  let anomaly = eccentric_anomaly (c 1 +. (days *. c 2)) e in
  let x = cos anomaly -. e and y = sin anomaly in
  let component i = (c i *. x) +. (c (i + 3) *. y) in
  let px = component 3 and py = component 4 and pz = component 5 in
  let xy = Float.hypot px py in
  { lon = atan2 py px; lat = atan2 pz xy; r = Float.hypot xy pz }

(* The cubic partition has zero derivative at both ends. Use the short
   longitude difference because atan2 and the element model wrap differently. *)
let blend u a b =
  let weight = u *. u *. (3. -. (2. *. u)) in
  let dl = b.lon -. a.lon in
  let turn = 2. *. Angular_geometry.pi in
  {
    lon = a.lon +. (weight *. (dl -. (turn *. Float.round (dl /. turn))));
    lat = a.lat +. (weight *. (b.lat -. a.lat));
    r = a.r +. (weight *. (b.r -. a.r));
  }

let apparent_position heliocentric epoch =
  observed
    (fun[@u] s ->
      let earth = cartesian s.earth in
      let t = s.centuries in
      let target jd = Precession.of_j2000 t (heliocentric jd) in
      let delay = light_time (target s.jd) earth in
      apparent_relative s earth (target (s.jd -. delay)))
    epoch
