let scan ?(nutation = false) step =
  if not (step = 0.5 || step = 1. || step = 2. || step = 4.) then
    invalid_arg "unsupported integration step";
  let forward = Dynamics.create step and backward = Dynamics.create (-.step) in
  let observer = Queries.observer nutation in
  fun body jd ->
    if body < 10 || body > 14 || not (jd >= 2305449. && jd <= 2634165.) then
      invalid_arg "invalid small-body query";
    (* NASA TP-20220014814, eqs. 3-4. The observer uses TT, the dynamical
       initial conditions and integration mesh use TDB. *)
    let orbit tt =
      let g = (357.53 +. (0.9856003 *. (tt -. Dynamics.epoch))) *. Angular_geometry.radians in
      let t = tt +. (((0.001658 *. sin g) +. (0.000014 *. sin (2. *. g))) /. 86400.) in
      Dynamics.spherical (if t >= Dynamics.epoch then forward else backward) body t
    in
    Minor_planet.apparent_position orbit (observer jd)

let batch step queries = Queries.ordered (scan step) queries
