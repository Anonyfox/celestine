open Delta_t_table

let positive_part x = if x < 0. then 0. else x

(* JS rounds each product before the next addition. Without this compiler
   barrier ARM64 can contract a multiply-add at a JD rounding threshold.
   Melange erases the primitive. *)
external rounded_product : float -> float = "%opaque"

(* DeltaTFloat.bucket_bracket and its interpolation operation graph. *)
let observed year =
  let left, mid = Array.unsafe_get year_index (int_of_float (ceil (year -. 1800.125))) in
  let row = if year <= Array.unsafe_get mid 0 then left else mid in
  Array.unsafe_get row 1
  +. (Array.unsafe_get row 6 *. (year -. Array.unsafe_get row 0) /. Array.unsafe_get row 7)

(* Affine.bucket_coordinate and bucket_table locate the adjacent rows.
   Affine.nearest_cutoff and grid_ownership decide which owns this JD.
   Affine.day_seconds bounds the final uncontracted multiply/add/subtract. *)
let inverse tt =
  let bucket =
    int_of_float ((tt -. (2451545. +. ((1799.125 -. 2000.) *. 365.25))) *. (1. /. 365.25))
  in
  let left, mid = Array.unsafe_get year_index bucket in
  let r = if tt <= Array.unsafe_get mid 3 then left else mid in
  tt
  -. (Array.unsafe_get r 5
     +. rounded_product ((tt -. Array.unsafe_get r 2) *. Array.unsafe_get r 4))

(* Horner evaluation with coefficients in ascending order. The degree is
   fixed in each era, so neither compiler needs an array or a closure. *)
let cubic x c0 c1 c2 c3 =
  let p = rounded_product (c3 *. x) +. c2 in
  let p = rounded_product (p *. x) +. c1 in
  rounded_product (p *. x) +. c0

let sextic x c0 c1 c2 c3 c4 c5 c6 = cubic x c0 c1 c2 (cubic x c3 c4 c5 c6)

(* FloatAudit.catalog_offset bounds the evaluated offset through all model interiors.
   Espenak–Meeus polynomials with the existing continuity tapers. After
   the final observation a cubic joins the long-term parabola at 2800. *)
let model y =
  if y < -500. then
    let u = (y -. 1820.) /. 100. in
    -20. +. rounded_product (32. *. u *. u) -. 0.02366094
  else if y < 500. then
    sextic (y /. 100.) 10583.6 (-1014.41) 33.78311 (-5.952053) (-0.1798452) 0.022174192
      0.0090316521
  else if y < 1600. then
    sextic
      ((y -. 1000.) /. 100.)
      1574.2 (-556.01) 71.23472 0.319781 (-0.8503463) (-0.005050998) 0.0083572073
    +. rounded_product (0.08711875 *. positive_part ((1000. -. y) /. 500.))
    -. rounded_product (0.25111454 *. positive_part ((y -. 1501.) /. 99.))
  else if y < 1700. then
    cubic (y -. 1600.) 120. (-0.9808) (-0.01532) (1. /. 7129.)
    -. rounded_product (0.16212793 *. positive_part (y -. 1699.))
  else if y < first then
    let x = y -. 1700. in
    cubic x 8.83 0.1603 (-0.0059285) (rounded_product (-1. /. 1174000. *. x) +. 0.00013336)
  else if y <= final_year then observed y
  else if y < 2800. then cubic ((y -. 2026.75) /. 773.25) 69.2 154.65 2891.221875 (-345.540625)
  else
    let x = (y -. 1825.) /. 100. in
    rounded_product (32.5 *. x *. x) -. 320.
