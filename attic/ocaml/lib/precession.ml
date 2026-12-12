open Vsop
open Angular_geometry

(* Meeus 21.7 angles in radians for the ecliptic and equinox of date. *)
let angles t =
  let arcsec = radians /. 3600. in
  let eta = t *. (47.0029 +. (t *. (-0.03302 +. (0.00006 *. t)))) *. arcsec
  and node = (629554.9824 +. (t *. (-869.8089 +. (0.03536 *. t)))) *. arcsec
  and p = t *. (5029.0966 +. (t *. (1.11113 -. (0.000006 *. t)))) *. arcsec in
  (eta, node, p)

(* Derivatives of the three precession angles in radians per TT day. *)
let angular_rates t =
  let unit = radians /. (3600. *. 36525.) in
  ( (47.0029 +. (t *. (-0.06604 +. (0.00018 *. t)))) *. unit,
    (-869.8089 +. (0.07072 *. t)) *. unit,
    (5029.0966 +. (t *. (2.22226 -. (0.000018 *. t)))) *. unit )

(* Rotate a Cartesian position and its optional velocity in AU/day.
   The final pole rotation adds directly to longitude and longitude rate. *)
let of_j2000_state t (v : Frames.vector) length velocity =
  let eta, node, p = angles t in
  let sn = sin node and cn = cos node and se = sin eta and ce = cos eta in
  let x = (cn *. v.x) +. (sn *. v.y) and y0 = (sn *. v.x) -. (cn *. v.y) in
  let y = (ce *. y0) -. (se *. v.z) and z = (se *. y0) +. (ce *. v.z) in
  let rate =
    match velocity with
    | None -> 0.
    | Some (d : Frames.vector) ->
        let de, dn, dp = angular_rates t in
        let dx = (cn *. d.x) +. (sn *. d.y) -. (dn *. y0) in
        let dy =
          (ce *. ((sn *. d.x) -. (cn *. d.y) +. (dn *. x))) -. (se *. d.z) -. (de *. z)
        in
        dn +. dp -. (((x *. dy) -. (y *. dx)) /. ((x *. x) +. (y *. y)))
  in
  (p +. node -. atan2 y x, asin (clamp_unit (z /. length)), rate)

let of_j2000 t body =
  let eta, node, p = angles t in
  let a = node -. body.lon and c = cos body.lat in
  let se = sin eta and ce = cos eta in
  let y = c *. sin a and z = sin body.lat in
  (* Meeus uses node minus longitude, hence the reversed intermediate y axis. *)
  {
    body with
    lon = p +. node -. atan2 ((ce *. y) -. (se *. z)) (c *. cos a);
    lat = asin (clamp_unit ((ce *. z) +. (se *. y)));
  }

(* Instantaneous angular velocity of the rotation above, in the ecliptic of
   date, radians/second. R = Rz(node+p) Rx(-eta) Rz(-node). *)
let frame_rate t : Frames.vector =
  let eta, node, p = angles t in
  let de, dn, dp = angular_rates t in
  let per_second = 1. /. 86400. in
  let c = cos (node +. p) and s = sin (node +. p) and h = dn *. sin eta in
  {
    x = ((-.de *. c) +. (h *. s)) *. per_second;
    y = ((-.de *. s) -. (h *. c)) *. per_second;
    z = (dp +. (dn *. (1. -. cos eta))) *. per_second;
  }
