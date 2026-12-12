(* Thirteen largest IAU 2000B longitude terms, in milliarcseconds.
   Delaunay arguments use degrees and TT centuries from J2000. *)

let longitude t =
  let rad = Angular_geometry.radians in
  let l = (135. +. (477199. *. t)) *. rad
  and solar = (358. +. (35999. *. t)) *. rad
  and f = (93.3 +. (483202.02 *. t)) *. rad
  and d = (297.9 +. (445267.1 *. t)) *. rad
  and node = (125.045 -. (1934.136 *. t)) *. rad in
  let twice_latitude = 2. *. (node +. f) in
  let twice_elongation = twice_latitude -. (2. *. d) in
  (((-17206. -. (17.5 *. t)) *. sin node)
  -. (1317. *. sin twice_elongation)
  -. (228. *. sin twice_latitude)
  +. (207. *. sin (2. *. node))
  +. (148. *. sin solar)
  +. (71. *. sin l)
  -. (52. *. sin (twice_elongation +. solar))
  -. (39. *. sin (twice_latitude -. node))
  -. (30. *. sin (twice_latitude +. l))
  +. (22. *. sin (twice_elongation -. solar))
  +. (16. *. sin ((2. *. d) -. l))
  +. (13. *. sin (twice_elongation -. node))
  +. (12. *. sin (twice_latitude -. l)))
  /. 3.6e6

(* Time is in TT centuries. The symmetric difference returns degrees/day. *)
let longitude_rate t =
  let dt = 0.001 /. 36525. in
  (longitude (t +. dt) -. longitude (t -. dt)) /. 0.002
