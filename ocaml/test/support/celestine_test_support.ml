(* Helpers shared by the exams: failure accounting, JSON fields, angle wrapping, and the rotation
   from JPL Horizons' frame of date (IAU 1976 precession, IAU 1980 obliquity) into ours (the
   precession derived in module 4, ≈ IAU 2006), so the exams measure positions, not conventions. *)

let failures = ref 0
let check name ok = if not ok then (incr failures; Printf.printf "FAIL %s\n" name)

(** Exit 1 after the report when any check failed. *)
let finish () = if !failures > 0 then (Printf.printf "%d failures\n" !failures; exit 1)

let num = function `Float x -> x | `Int i -> float_of_int i | _ -> nan
let field k = function `Assoc l -> (try List.assoc k l with Not_found -> `Null) | _ -> `Null
let str = function `String s -> s | _ -> ""
let wrap x = x -. (360.0 *. Float.round (x /. 360.0))

(** A direction (lon, lat), degrees, of the IAU 1976/1980 mean ecliptic and equinox of date at TT
    [jd], in ours: back to J2000 by Lieske's ζ, θ, z and the IAU 1980 obliquity, forward by module
    4's Fukushima–Williams angles. *)
let to_our_frame jd lon lat =
  let as_ = Float.pi /. 648000.0 and d2r = Float.pi /. 180.0 in
  let t = (jd -. 2451545.0) /. 36525.0 in
  let zeta = ((2306.2181 *. t) +. (0.30188 *. t *. t) +. (0.017998 *. t *. t *. t)) *. as_
  and z = ((2306.2181 *. t) +. (1.09468 *. t *. t) +. (0.018203 *. t *. t *. t)) *. as_
  and theta = ((2004.3109 *. t) -. (0.42665 *. t *. t) -. (0.041833 *. t *. t *. t)) *. as_
  and eps = (84381.448 -. (46.815 *. t) -. (0.00059 *. t *. t) +. (0.001813 *. t *. t *. t)) *. as_ in
  let r1 a (x, y, z) = (x, (cos a *. y) +. (sin a *. z), (-.sin a *. y) +. (cos a *. z)) in
  let r2 a (x, y, z) = ((cos a *. x) -. (sin a *. z), y, (sin a *. x) +. (cos a *. z)) in
  let r3 a (x, y, z) = ((cos a *. x) +. (sin a *. y), (-.sin a *. x) +. (cos a *. y), z) in
  let l = lon *. d2r and b = lat *. d2r in
  let v = r3 zeta (r2 (-.theta) (r3 z (r1 (-.eps) (cos b *. cos l, cos b *. sin l, sin b)))) in
  let horner c = Array.fold_right (fun a acc -> a +. (t *. acc)) c 0.0 in
  let g = horner Celestine.Frames_data.fw_gamma *. as_ and ph = horner Celestine.Frames_data.fw_phi *. as_
  and ps = horner Celestine.Frames_data.fw_psi *. as_ in
  let x, y, z = r3 (-.ps) (r1 ph (r3 g v)) in
  (Float.atan2 y x /. d2r, Float.atan2 z (Float.sqrt ((x *. x) +. (y *. y))) /. d2r)

(** Our longitude minus Horizons' for a direction (lon, lat) of their frame of date. *)
let frame_offset ?(lat = 0.0) jd lon = wrap (fst (to_our_frame jd lon lat) -. lon)
