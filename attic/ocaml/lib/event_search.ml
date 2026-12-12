type event = {
  jd : Time.tt;
  jd_ut : Time.ut; [@mel.as "jdUT"]
  target : float;
  retrograde : bool;
}
(** Angle crossings and rate reversals over inclusive TT intervals. Each sample interval must
    contain less than half a turn and at most one reversal. *)

let record t target retrograde =
  let jd = Time.tt_of_jd t in
  { jd; jd_ut = Time.to_ut jd; target; retrograde }

let check_interval a b =
  if not (Float.is_finite a && Float.is_finite b && a <= b) then
    invalid_arg "invalid TT interval"

let boundaries body other =
  match Ephemeris.model_boundaries body with
  | Some _ as limits -> limits
  | None -> Option.bind other Ephemeris.model_boundaries

let segments limits start stop visit =
  let a = Time.jd_of_tt start and b = Time.jd_of_tt stop in
  check_interval a b;
  (* Both fitted-series limits lie in the same binary exponent bin, where
     adjacent representable Julian dates differ by exactly 2^-31 days. *)
  let ulp = 0x1p-31 in
  match limits with
  | Some (lo, hi) ->
      let lo = Time.jd_of_tt lo and hi = Time.jd_of_tt hi in
      let part x y = if x <= y then visit x y in
      part a (min b (lo -. ulp));
      part (max a lo) (min b hi);
      part (max a (hi +. ulp)) b
  | None -> visit a b

let step = function
  | `Moon | `TrueLilith | `TrueNorthNode | `TrueSouthNode -> 0.5
  | `Mercury -> 1.
  | _ -> 2.

(* Use successive secants while they advance inside the sign bracket. A
   rounded endpoint tries its neighbour. Bisect at least every eight trials
   so an ill-conditioned secant cannot stall on one side of the bracket. *)
let station_root f a b left right =
  let lo = ref a and hi = ref b and x = ref a and y = ref b in
  let fx = ref left and fy = ref right and trial = ref 0 in
  while !lo <> !hi do
    let middle = !lo +. ((!hi -. !lo) *. 0.5) in
    if middle = !lo || middle = !hi then (
      lo := middle;
      hi := middle)
    else begin
      let sec = !y -. (!fy *. (!y -. !x) /. (!fy -. !fx)) in
      let candidate =
        if sec <> !y then sec
        else
          let ulp = abs_float !y *. 0x1p-52 in
          if !y = !lo then !y +. ulp else !y -. ulp
      in
      let t =
        if !trial land 7 <> 7 && candidate > !lo && candidate < !hi then candidate else middle
      in
      let v = f t in
      if v = 0. then (
        lo := t;
        hi := t)
      else if v < 0. = (left < 0.) then lo := t
      else hi := t;
      x := !y;
      fx := !fy;
      y := t;
      fy := v;
      incr trial
    end
  done;
  !lo

(* Starting inside two overlapping disks, bracket one limb contact up to the
   supplied model/window limit. The bracket always goes into the solver in TT order. *)
let contact_root f center gap limit =
  if gap = 0. then Some center
  else
    let rec search dt =
      let t = if limit < center then max limit (center -. dt) else min limit (center +. dt) in
      let v = f t in
      if v = 0. then Some t
      else if v > 0. then
        Some
          (if t < center then station_root f t center v gap else station_root f center t gap v)
      else if t = limit then None
      else search (dt *. 2.)
    in
    search (1. /. 32.)

(* Retain three samples bracketing a minimum (direction +1) or maximum
   (-1). A parabolic vertex accelerates smooth extrema; a golden-section
   step contracts the wider side for cusps, monotonic data and flat tops. *)
let extremum f direction left middle right value =
  let tol = max 1e-14 (abs_float middle *. Float.epsilon *. 0.65) in
  let rec search a fa x fx b fb =
    let l = x -. a and r = b -. x in
    if max l r <= 2. *. tol then (x, direction *. fx)
    else
      let p = l *. (fb -. fx) and q = r *. (fa -. fx) in
      let vertex = 0.5 *. ((r *. q) -. (l *. p)) /. (q +. p) in
      let step =
        if vertex > -0.9 *. l && vertex < 0.9 *. r && abs_float vertex >= tol then vertex
        else if l > r then -0.3819660112501051 *. l
        else 0.3819660112501051 *. r
      in
      let t = x +. step in
      if t = x || t = a || t = b then (x, direction *. fx)
      else
        let ft = direction *. f t in
        if t < x then if ft < fx then search a fa t ft x fx else search t ft x fx b fb
        else if ft < fx then search x fx t ft b fb
        else search a fa x fx t ft
  in
  search left (direction *. f left) middle (direction *. value) right (direction *. f right)

let scan f a b step segment =
  let rec loop x left =
    if x < b then (
      let y = min b (x +. step) in
      if x = y then invalid_arg "TT interval exceeds numerical resolution";
      let right = f y in
      segment x left y right [@u];
      loop y right)
    else if a = b then segment a left b left [@u]
  in
  loop a (f a)

(* Blocks are integer multiples of each eligible body's regular mesh.
   Rejected blocks do not call the ephemeris. Retained blocks use the
   original station and endpoint logic, including a zero-length interval. *)
let screened_scan enclosure levels f a b stride segment =
  let open Longitude_enclosure in
  let stride = if enclosure.monotone_solar then enclosure.block else stride in
  let rec visit x left =
    let y = min b (x +. enclosure.block) in
    let right = enclosure.centre y in
    let h = y -. x in
    let margin = enclosure.radius +. (enclosure.curvature *. h *. h /. 8.) in
    if possible levels left right margin then scan f x y stride segment;
    if y < b then visit y right
  in
  visit a (enclosure.centre a)

let solar_track t =
  let l, v = Sun_model.track t in
  (Angular_geometry.wrap l, v)

let track ~include_nutation body =
  match body with
  | `Moon -> Moon_model.track ~include_nutation
  | `Sun when not include_nutation -> solar_track
  | _ ->
      fun t ->
        let p = Ephemeris.get_position ~include_nutation body (Time.tt_of_jd t) in
        (p.longitude, p.longitude_speed)

let lunar_elongation t =
  let l, v = Moon_model.track ~include_nutation:false t in
  let s, w = solar_track t in
  (l -. s, v -. w)

let relative_sample ~include_nutation body other =
  match other with
  | None -> track ~include_nutation body
  | Some b when b = `Moon || body = `Moon ->
      let first = track ~include_nutation body and second = track ~include_nutation b in
      fun t ->
        let l, v = first t and r, w = second t in
        (l -. r, v -. w)
  | Some b ->
      fun t ->
        let at = Ephemeris.positions_at ~include_nutation (Time.tt_of_jd t) in
        let l = at body and r = at b in
        (l.longitude -. r.longitude, l.longitude_speed -. r.longitude_speed)

(* Safeguarded Newton on one continuous, monotone arc. Near a station
   the derivative can vanish, in which case the bracket still contracts. *)
let crossing_root ?slopes sample angle a b fa fb =
  let rec loop i a b fa fb t =
    let l, r = sample t in
    let f = Angular_geometry.principal (l -. angle) in
    let correction = f /. r in
    if f = 0. || abs_float correction <= 2e-10 then (t, r)
    else
      let a, b, fa, fb = if f < 0. = (fa < 0.) then (t, b, f, fb) else (a, t, fa, f) in
      let mid = a +. ((b -. a) *. 0.5) in
      if t -. correction = t then (t, r)
      else if mid = a || mid = b then ((if abs_float fa < abs_float fb then a else b), r)
      else
        let next = t -. correction in
        loop (i + 1) a b fa fb (if i mod 4 <> 3 && next > a && next < b then next else mid)
  in
  let span = b -. a in
  let u = fa /. (fa -. fb) in
  let u =
    match slopes with
    | None -> u
    | Some (r, s) ->
        (* One Newton step on the cubic Hermite interpolant at the secant seed.
         The linear part vanishes there. Fall back if it leaves the bracket. *)
        let delta = fb -. fa in
        let l = (r *. span) -. delta and h = delta -. (s *. span) in
        let w = 1. -. u in
        let v = (w *. l) +. (u *. h) in
        let guess = u -. (u *. w *. v /. (delta +. ((w -. u) *. v) +. (u *. w *. (h -. l)))) in
        if guess > 0. && guess < 1. then guess else u
  in
  let t = a +. (u *. span) in
  loop 0 a b fa fb (if t > a && t < b then t else a +. ((b -. a) *. 0.5))

let modern_start = 2378497.
and modern_end = 2524594.

let modern_interval start stop =
  Time.jd_of_tt start >= modern_start && Time.jd_of_tt stop <= modern_end

let station_stride body start stop =
  match body with
  | `Mercury -> if modern_interval start stop then 8. else 4.
  | `Venus -> 8.
  | `Mars -> 12.
  | `Jupiter | `Saturn | `Uranus | `Neptune | `Pluto | `Chiron -> 20.
  | _ -> step body

(* A touching longitude must have the same timestamp in clipped searches.
   Re-solve only actual touches on the same origin-anchored grid as stations.
   Relative rates use their conservative cadence. Neither grid crosses a model cut. *)
let turn_grid body other =
  let limits = boundaries body other in
  fun t ->
    let tt = Time.tt_of_jd t in
    let stride =
      match other with None -> station_stride body tt tt | Some b -> min (step body) (step b)
    in
    let a = stride *. floor (t /. stride) in
    let lo, hi =
      match (body, other) with
      | `Mercury, None when t < modern_start -> (neg_infinity, modern_start)
      | `Mercury, None when t > modern_end -> (modern_end, infinity)
      | `Mercury, None -> (modern_start, modern_end)
      | _ -> (neg_infinity, infinity)
    in
    let lo, hi =
      match limits with
      | None -> (lo, hi)
      | Some (first, last) ->
          let f = Time.jd_of_tt first and l = Time.jd_of_tt last in
          if t < f then (lo, min hi (f -. 0x1p-31))
          else if t > l then (max lo (l +. 0x1p-31), hi)
          else (max lo f, min hi l)
    in
    (max a lo, min (a +. stride) hi)

(* Each level carries its caller's identity. Locate only levels reached by
   this arc. A reversal splits the arc before any levels are considered. *)
let regular_scan = fun[@u] f a b stride segment -> scan f a b stride segment

let sweep ?(visit = regular_scan) ~turn_grid sample levels stride start stop emit =
  let n = Array.length levels in
  let lower = Longitude_enclosure.lower levels in
  (* Independent brackets can move a computed Mercury station by a few
     milliseconds while changing its longitude by under 8e-12 degrees.
     Only a confirmed reversal uses an angular resolution test. *)
  let turn_resolution = 2e-11 in
  let touching t =
    let a, b = turn_grid t in
    let speed t = snd (sample t) in
    let l = speed a and r = speed b in
    if l = 0. then Some a
    else if r = 0. then Some b
    else if l < 0. <> (r < 0.) then Some (station_root speed a b l r)
    else None
  in
  let endpoint_rate t residual rate =
    if
      abs_float residual <= turn_resolution
      && abs_float rate <= 1e-8
      && rate <> 0.
      && (t = start || t = stop)
    then
      match touching t with
      | Some turn when abs_float (turn -. t) <= 1. /. 86400. -> 0.
      | _ -> rate
    else rate
  in
  let report id t rate =
    if rate <> 0. then emit id t rate [@u]
    else
      match touching t with
      | Some turn when turn >= start && turn <= stop -> emit id turn 0. [@u]
      | _ -> ()
  in
  let arc ~own_left a (l, r) b (m, s) =
    let left = Angular_geometry.wrap l in
    let right = left +. Angular_geometry.principal (m -. l) in
    let eps = 1e-8 in
    let range shift =
      let lo = min left right -. shift -. eps and hi = max left right -. shift +. eps in
      let i = ref (lower lo) in
      while !i < n && fst levels.(!i) <= hi do
        let angle, id = levels.(!i) in
        let x = left -. (angle +. shift) and y = right -. (angle +. shift) in
        let isolated = r <> 0. || s <> 0. || x <> y in
        let r = endpoint_rate a x r and s = endpoint_rate b y s in
        let near v rate =
          if rate = 0. then abs_float v <= turn_resolution
          else v = 0. || (abs_float v <= eps && abs_float (v /. rate) <= 5e-10)
        in
        let at_left = near x r and at_right = near y s in
        if isolated && at_left && (r <> 0. || own_left) then report id a r;
        if isolated && at_right then report id b s;
        (if x *. y < 0. && not (at_left || at_right) then
           let t, v = crossing_root ~slopes:(r, s) sample angle a b x y in
           (emit id t v [@u]));
        incr i
      done
    in
    range 0.;
    if min left right <= eps then range (-360.);
    if max left right >= 360. -. eps then range 360.
  in
  if n > 0 then
    visit sample start stop stride (fun[@u] x ((_, r) as left) y ((_, s) as right) ->
        if r *. s < 0. then (
          let t = station_root (fun t -> snd (sample t)) x y r s in
          let mid = (fst (sample t), 0.) in
          arc ~own_left:(x = start) x left t mid;
          arc ~own_left:false t mid y right)
        else arc ~own_left:(x = start) x left y right)
    [@u]

let sorted compare xs =
  let result = Array.of_list xs in
  Array.stable_sort compare result;
  result

(* Most callers collected already distinct hits. Keep the sorted array in that
   case; only a shared endpoint requires compacting a duplicate. *)
let unique compare xs =
  let a = sorted compare xs in
  let n = Array.length a in
  if n <= 1 then a
  else
    let write = ref 1 in
    for i = 1 to n - 1 do
      (* 1 <= write <= i < n across the in-place compaction. *)
      let item = Array.unsafe_get a i in
      if compare (Array.unsafe_get a (!write - 1)) item <> 0 then (
        if !write <> i then Array.unsafe_set a !write item;
        incr write)
    done;
    if !write = n then a else Array.sub a 0 !write

let sorted_levels xs = sorted (fun (x, _) (y, _) -> Float.compare x y) xs

(* Use wider arcs only on the sampled modern interval. The geocentric Moon
   outruns each major planet throughout it; eight days remain below half a
   relative turn. Relative rates of two planets can reverse even when neither
   body is stationary, so they keep the conservative two-body cadence. *)
let slower_than_moon = function
  | `Sun | `Mercury | `Venus | `Mars | `Jupiter | `Saturn | `Uranus | `Neptune | `Pluto -> true
  | _ -> false

let search_stride body other start stop =
  let conservative =
    match other with None -> step body | Some b -> min (step body) (step b)
  in
  if not (modern_interval start stop) then conservative
  else
    match (body, other) with
    | `Moon, None -> 8.
    | `Moon, Some b when slower_than_moon b -> 8.
    | b, Some `Moon when slower_than_moon b -> 8.
    | `Sun, None -> 16.
    | `Mercury, None -> 8.
    | `Venus, None -> 8.
    | `Mars, None -> 12.
    | (`Jupiter | `Saturn | `Uranus | `Neptune | `Pluto), None -> 16.
    | _ -> conservative

let ordered_events =
  unique (fun a b ->
      let c = compare a.jd b.jd in
      if c <> 0 then c else compare a.target b.target)

(* OrbitKernel.solar_turns. Lift each target once per revolution, preserving
   caller labels even when multiple targets normalize to the same angle. *)
let solar_turns levels offset lo hi emit =
  Array.iter
    (fun (angle, label) ->
      for
        k = int_of_float (ceil ((lo -. angle) /. 360.))
        to int_of_float (floor ((hi -. angle) /. 360.))
      do
        let t = Sun_model.time_at_longitude (offset +. angle +. (360. *. float_of_int k)) in
        (emit label t [@u])
      done)
    levels

let crossings_with ?(visit = regular_scan) ?(touches = true) sample relative_to body levels
    start stop =
  let stride = search_stride body relative_to start stop in
  let found = ref [] in
  segments (boundaries body relative_to) start stop (fun a b ->
      sweep ~visit ~turn_grid:(turn_grid body relative_to) sample levels stride a b
        (fun[@u] angle t rate ->
          if touches || rate <> 0. then found := record t angle (rate < 0.) :: !found));
  ordered_events !found

let crossings_at ?(touches = true) ~include_nutation ~relative_to body levels start stop =
  let search visit =
    crossings_with ~visit ~touches
      (relative_sample ~include_nutation body relative_to)
      relative_to body levels start stop
  in
  if Array.length levels = 0 then (
    check_interval (Time.jd_of_tt start) (Time.jd_of_tt stop);
    [||])
  else if relative_to <> None || not (modern_interval start stop) then search regular_scan
  else
    match Longitude_enclosure.for_body ~include_nutation body with
    | None -> search regular_scan
    | Some enclosure ->
        let scan () =
          search (fun[@u] f a b stride segment ->
              screened_scan enclosure levels f a b stride segment)
        in
        if (not enclosure.monotone_solar) || include_nutation then scan ()
        else
          (* OrbitKernel.solar_window. Use the original sweep at either
             uncertain endpoint, including a zero-length window on a ray. *)
          let a = Time.jd_of_tt start and b = Time.jd_of_tt stop in
          check_interval a b;
          let l = enclosure.centre a and u = enclosure.centre b in
          let near x = Longitude_enclosure.possible levels x x enclosure.radius in
          if near l || near u then scan ()
          else
            let found = ref [] in
            solar_turns levels 0. l u (fun[@u] label t ->
                found := record t label false :: !found);
            ordered_events !found

let crossings ?(touches = true) ?(include_nutation = false) ?relative_to body targets start stop
    =
  if not (Array.for_all Float.is_finite targets) then
    invalid_arg "expected finite target angles";
  let levels =
    sorted_levels (List.map (fun x -> (Angular_geometry.wrap x, x)) (Array.to_list targets))
  in
  crossings_at ~touches ~include_nutation ~relative_to body levels start stop

(* Each level carries its original longitude through the sweep. *)
let zodiac_levels =
  [|
    (0., 0.);
    (30., 30.);
    (60., 60.);
    (90., 90.);
    (120., 120.);
    (150., 150.);
    (180., 180.);
    (210., 210.);
    (240., 240.);
    (270., 270.);
    (300., 300.);
    (330., 330.);
  |]

let phase_levels = [| (0., 0.); (90., 90.); (180., 180.); (270., 270.) |]

let ingresses ?(include_nutation = false) body start stop =
  crossings_at ~touches:false ~include_nutation ~relative_to:None body zodiac_levels start stop

let lunar_phases start stop =
  crossings_with lunar_elongation (Some `Sun) `Moon phase_levels start stop

(* An ingress target is an exact multiple of 30 in [0,330]. At a
   retrograde crossing the following span is on its lower-longitude side. *)
let entered_sign target retrograde =
  let cusp = int_of_float (target /. 30.) in
  if retrograde then (cusp + 11) mod 12 else cusp

(* The scan and refinement brackets are anchored to TT, independent of how the
   caller partitions a window. Never interpolate over a fitted-model boundary. *)
let grid_segments limits a b stride visit =
  check_interval a b;
  let left = (floor (a /. stride) -. 1.) *. stride
  and right = (floor (b /. stride) +. 2.) *. stride in
  if left >= a || right <= b then invalid_arg "TT interval exceeds numerical resolution";
  segments limits (Time.tt_of_jd left) (Time.tt_of_jd right) (fun lo hi ->
      if lo <= b && hi >= a then visit lo hi)

let next_grid t step hi =
  let u = (floor (t /. step) +. 1.) *. step in
  if u <= t then invalid_arg "TT interval exceeds numerical resolution";
  min hi u
