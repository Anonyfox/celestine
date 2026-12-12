open Vsop
open Observation

let position origin longitude latitude radius epoch =
  observed
    (fun[@u] s ->
      let earth = cartesian s.earth in
      let t = tau s.jd in
      let planet_series orders mean = Harmonics.series ~full:false ~leading:18 ~mean orders t in
      let lon, dl = planet_series longitude (Array.unsafe_get (Array.unsafe_get longitude 1) 0)
      and lat, db = planet_series latitude 0.
      and r, dr = planet_series radius 0. in
      let delay = light_time { lon; lat; r } earth in
      let l, b, d =
        apparent_relative s earth
          { lon = lon -. (delay *. dl); lat = lat -. (delay *. db); r = r -. (delay *. dr) }
      in
      (l +. origin, b, d))
    epoch

(* The retained VSOP87D tables are decimal publications. Store each phase
   and frequency as a mantissa with its decimal scale. All mantissas and
   powers of ten here are exactly representable in binary64. *)
let decode data =
  let read = Packed_integers.reader ~radix:48 data (ref 0) in
  let count () = int_of_float (read () [@u]) in
  let scales = [| 1.; 10.; 100.; 1000.; 10000.; 100000.; 1000000.; 10000000. |] in
  let decimal () =
    let v = (read () [@u]) in
    floor (v *. 0.125) /. scales.(int_of_float v land 7)
  in
  let axis () =
    Array.init (count ()) (fun _ ->
        Array.init (3 * count ()) (fun i -> if i mod 3 = 0 then read () [@u] else decimal ()))
  in
  let longitude = axis () in
  let latitude = axis () in
  (longitude, latitude, axis ())

let packed_position orders epoch =
  let longitude, latitude, radius = Immutable_table.get orders in
  position 0. longitude latitude radius epoch
