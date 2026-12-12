open Lunar_arguments
open Observation

let wave = Harmonics.sine

(* The truncated node/apogee series use Meeus's mean arguments in degrees.
   Keep the angular origin used to derive these point models. *)
let arguments t =
  let angle law = Angular_geometry.radians *. value law t in
  ( angle (297.8501921, 445267.1114034, -0.0018819, 1. /. 545868., -1. /. 113065000., 0.),
    angle (357.5291092, 35999.0502909, -0.0001536, 1. /. 24490000., 0., 0.),
    angle (134.9633964, 477198.8675055, 0.0087414, 1. /. 69699., -1. /. 14712000., 0.),
    angle (93.272095, 483202.0175233, -0.0036539, -1. /. 3526000., 1. /. 863310000., 0.) )

let true_node t =
  let d, m, mp, f = arguments t in
  mean_node t
  +. ((-1.4979 *. wave (2. *. (d -. f)))
     +. (-0.15 *. wave m)
     +. (-0.1226 *. wave (2. *. d))
     +. (0.1176 *. wave (2. *. f))
     +. (-0.0801 *. wave (2. *. (mp -. f)))
     +. (0.0943 *. wave (2. *. (d +. f)))
     +. (0.0582 *. wave ((2. *. d) -. mp))
     +. (-0.0539 *. wave (mp -. (2. *. f)))
     +. (-0.0458 *. wave ((2. *. d) -. m))
     +. (0.0327 *. wave ((2. *. d) +. mp))
     +. (-0.0304 *. wave (mp +. (2. *. f)))
     +. (-0.0173 *. wave (2. *. (d -. mp)))
     +. (-0.0168 *. wave (m +. (2. *. f)))
     +. (0.0119 *. wave mp)
     +. (0.0107 *. wave (m -. (2. *. f)))
     +. (-0.0102 *. wave ((2. *. d) +. m))
     +. (-0.0081 *. wave (2. *. mp)))

let true_apogee t =
  let d, m, mp, f = arguments t in
  mean_apogee t
  +. ((-1.6769 *. wave ((2. *. d) -. mp))
     +. (0.4589 *. wave (2. *. d))
     +. (-0.1856 *. wave mp)
     +. (-0.112 *. wave (2. *. f))
     +. (0.0455 *. wave ((2. *. d) -. (2. *. mp)))
     +. (-0.0387 *. wave d)
     +. (-0.0291 *. wave (2. *. mp))
     +. (0.0234 *. wave ((2. *. d) -. m))
     +. (-0.0197 *. wave (d -. mp))
     +. (0.0182 *. wave ((2. *. d) +. mp))
     +. (-0.0143 *. wave ((2. *. d) -. m -. mp))
     +. (-0.0121 *. wave m)
     +. (0.0118 *. wave (d +. mp))
     +. (-0.0111 *. wave ((2. *. f) -. (2. *. d)))
     +. (0.0074 *. wave ((2. *. d) +. m)))

let position longitude ~south ~include_speed ~include_nutation jd =
  let angle time =
    let t = centuries time in
    longitude t +. if include_nutation then Nutation.longitude t else 0.
  in
  let speed =
    if include_speed then (angle (jd +. 0.01) -. angle (jd -. 0.01)) /. 0.02 else 0.
  in
  {
    longitude =
      (let north = Angular_geometry.wrap (angle jd) in
       if south then Angular_geometry.opposite north else north);
    latitude = 0.;
    distance = 0.;
    longitude_speed = speed;
    is_retrograde = speed < 0.;
  }
