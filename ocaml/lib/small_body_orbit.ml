(* The original fit covers the retarded samples at both inclusive published
   endpoints. Keep those observations entirely on that fit. *)
let fitted_start = 2378496.75
and fitted_end = 2524594.25

(* One day covers light travel and the centered speed stencil for all five
   orbits. Away from a join every sample uses a single segment evaluator. *)
let trajectory (early, late) series jd =
  if jd > fitted_start +. 1. && jd < fitted_end -. 1. then Chebyshev.trajectory series jd
  else
    let lower = jd < fitted_start +. 1. in
    let extension, ellipse, limit = if lower then early else late in
    let edge = if lower then fitted_start else fitted_end in
    let outward t = if lower then edge -. t else t -. edge in
    let reach = outward limit in
    let extrapolate t = Minor_planet.conic ellipse (t -. limit) in
    let d = outward jd in
    if d > reach +. 1. then extrapolate
    else
      let exterior = Chebyshev.trajectory extension jd in
      if d > 5. && d < reach -. 5. then exterior
      else
        let inside = Chebyshev.trajectory series edge in
        fun t ->
          let offset = outward t in
          if offset <= 0. then inside t
          else if offset < 4. then Minor_planet.blend (offset /. 4.) (inside t) (exterior t)
          else if offset <= reach -. 4. then exterior t
          else if offset >= reach then extrapolate t
          else Minor_planet.blend ((offset -. reach +. 4.) /. 4.) (exterior t) (extrapolate t)
