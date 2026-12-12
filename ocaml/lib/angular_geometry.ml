(* Celestine.pi_binary64 and pi_literal prove the unique nearest value.
   Keeping this constant local avoids initializing Melange.Float for π alone. *)
let pi = 3.141592653589793
let radians = 0.017453292519943295 (* pi / 180 *)

(* Shared circular geometry. Trigonometric model angles are radians; the
   longitude, difference and sign functions below accept degrees. *)
let clamp_unit x = if x < -1. then -1. else if x > 1. then 1. else x

(* Degrees. Ordered longitudes retain 360 as a sentinel for a negative
   remainder too small to distinguish from zero after adding a turn. *)
let ordered x =
  let r = if abs_float x < 360. then x else mod_float x 360. in
  if r < 0. then r +. 360. else r

let wrap x =
  let r = ordered x in
  if r = 360. then 0. else r

let opposite x =
  if x >= 180. then x -. 180.
  else
    let r = x +. 180. in
    if r = 360. then 0. else r

let short_arc r = if r > 180. then r -. 360. else if r < -180. then r +. 360. else r
let principal x = short_arc (if abs_float x <= 360. then x else mod_float x 360.)

let sign_of_principal x =
  (* Sign boundaries are integral degrees. Reduce after flooring so even a
     negative subnormal stays on the Pisces side of zero. *)
  let degree = int_of_float (floor x) in
  (if degree < 0 then degree + 360 else degree) / 30

let difference_of_principals a b =
  let diff = b -. a in
  if diff > 180. then b -. 180. -. (a +. 180.)
  else if diff < -180. then b +. 180. -. (a -. 180.)
  else diff
