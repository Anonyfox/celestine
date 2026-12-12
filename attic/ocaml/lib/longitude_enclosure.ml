(* Fixed rays in angular coordinates are target + 360*k (formal/Celestine.lean).
   Work on a lifted chord so the screen needs neither atan2 nor sin/cos. *)
type t = {
  centre : float -> float;
  radius : float;
  curvature : float;
  block : float;
  monotone_solar : bool;
}

let for_body ~include_nutation body =
  (* The 1e-6 degree allowance also covers the sweep's endpoint tolerance.
     The proof and coefficient audit use |T| <= 2.01 Julian centuries. *)
  let extra = 0.000001 +. if include_nutation then 0.006 else 0. in
  let lunar law offset radius =
    Some
      {
        centre = (fun t -> offset +. law (Time.to_julian_centuries t));
        radius = radius +. extra;
        curvature = 2e-11;
        block = 64.;
        monotone_solar = false;
      }
  in
  match body with
  | `Sun ->
      Some
        {
          centre = Sun_model.mean;
          radius = Solar_series.excursion +. extra;
          curvature = 0.;
          (* The full solar rate stays positive and below 1.05 degrees/day
             including nutation, so this arc advances less than half a turn. *)
          block = 128.;
          monotone_solar = true;
        }
  | `NorthNode -> lunar Lunar_arguments.mean_node 0. 0.
  | `SouthNode -> lunar Lunar_arguments.mean_node 180. 0.
  | `TrueNorthNode -> lunar Lunar_arguments.mean_node 0. 3.
  | `TrueSouthNode -> lunar Lunar_arguments.mean_node 180. 3.
  | `Lilith -> lunar Lunar_arguments.mean_apogee 0. 0.
  | `TrueLilith -> lunar Lunar_arguments.mean_apogee 0. 4.
  | _ -> None

let lower levels (x : float) =
  let rec search lo hi =
    if lo = hi then lo
    else
      let m = (lo + hi) / 2 in
      if fst levels.(m) < x then search (m + 1) hi else search lo m
  in
  search 0 (Array.length levels)

let possible levels centre_a centre_b margin =
  let lo = min centre_a centre_b -. margin and hi = max centre_a centre_b +. margin in
  (* Find the first target ray clockwise from lo, including a coincident ray. *)
  let x = Angular_geometry.wrap lo in
  let i = lower levels x in
  let next = if i = Array.length levels then fst levels.(0) +. 360. else fst levels.(i) in
  next -. x <= hi -. lo
