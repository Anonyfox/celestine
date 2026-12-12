type angles = {
  ascendant : float;
  midheaven : float;
  descendant : float;
  imum_coeli : float; [@mel.as "imumCoeli"]
}

type system =
  [ `equal | `whole_sign | `porphyry | `placidus | `koch | `regiomontanus | `campanus ]

type frame = {
  theta : float;
  sin_theta : float;
  cos_theta : float;
  semi_arc : float;
  phi : float;
  semi_arc_deficit : float;
  polar : bool;
  se : float;
  ce : float;
  tp : float;
  angles : angles;
}

type division = {
  requested : system;
  system : system;
  angles : angles;
  cusps : float array;
  decreasing : bool;
}

let rad = Angular_geometry.radians
let wrap = Angular_geometry.wrap
let lon y x = wrap (atan2 y x /. rad)
let opposite = Angular_geometry.opposite

let axes ascendant midheaven =
  { ascendant; midheaven; descendant = opposite ascendant; imum_coeli = opposite midheaven }

let frame ~armc ~latitude ~obliquity =
  let lat = abs_float latitude in
  if not (Float.is_finite armc && lat < 90. && obliquity >= 0. && obliquity < 90.) then
    invalid_arg "invalid house frame";
  let armc = wrap armc in
  let theta = armc *. rad and eps = obliquity *. rad and phi = latitude *. rad in
  let se = sin eps and ce = cos eps and tp = tan phi in
  let s = sin theta and c = cos theta in
  let polar_lat = 90. -. obliquity in
  (* Subtract the larger angle first to retain the gap near the polar circle. *)
  let polar_gap = if lat >= 45. then 90. -. lat -. obliquity else polar_lat -. lat in
  let semi_arc = tp *. tan eps in
  let denominator = -.((se *. tp) +. (ce *. s)) in
  let ascendant =
    if abs_float c < 1e-5 && abs_float denominator < 1e-5 then begin
      (* Near coincidence the two denominator terms cancel. Express the
         separation from the polar circle and the meridian directly. *)
      let north = latitude >= 0. in
      let delta = (armc -. if north then 270. else 90.) *. rad in
      if lat = polar_lat && delta = 0. then invalid_arg "ecliptic coincides with horizon";
      let cp = cos phi and half = sin (delta *. 0.5) in
      let y = cp *. sin delta
      and x = sin (polar_gap *. rad) -. (2. *. ce *. cp *. half *. half) in
      if north then lon y x else lon (-.y) (-.x)
    end
    else lon c denominator
  and midheaven = lon s (ce *. c) in
  {
    theta;
    sin_theta = s;
    cos_theta = c;
    semi_arc;
    semi_arc_deficit =
      (if abs_float semi_arc > 0.99 then sin (polar_gap *. rad) /. (cos phi *. ce)
       else 1. -. abs_float semi_arc);
    phi;
    polar = lat >= polar_lat;
    se;
    ce;
    tp;
    angles = axes ascendant midheaven;
  }

let validate_site ~latitude ~longitude ut =
  if not (Float.is_finite (Time.jd_of_ut ut) && abs_float longitude <= 180. && abs_float latitude < 90.)
  then invalid_arg "invalid angle site"

let at_scales ~latitude ~longitude ut tt =
  if not (Float.is_finite (Time.jd_of_ut ut) && abs_float longitude <= 180.) then
    invalid_arg "invalid longitude";
  frame
    ~armc:(Time.greenwich_mean_sidereal_time ut +. longitude)
    ~latitude ~obliquity:(Frames.mean_obliquity tt)

let at_ut ~latitude ~longitude ut = at_scales ~latitude ~longitude ut (Time.to_tt ut)
let angles ~latitude ~longitude ut = (at_ut ~latitude ~longitude ut).angles

let quadrants asc mc h11 h12 h2 h3 =
  [|
    asc;
    h2;
    h3;
    opposite mc;
    opposite h11;
    opposite h12;
    opposite asc;
    opposite h2;
    opposite h3;
    mc;
    h11;
    h12;
  |]

let sqrt_three = 1.7320508075688772

(* Right ascension of a Placidus cusp solves x = base + k asin(q sin x).
   Below the polar circle |q| < 1 and k <= 2/3, so there is one root.
   Work in offsets from base to avoid cancellation in the residual. *)
let placidus_cusp f offset n =
  (* Let u be one third of the ascensional difference. The cusp satisfies
     sin(3u) = q sin(base + n*u), with n = 1 or 2 and |u| <= pi/6.
     Use tan(u/2) for the iteration so only the initial rotation and final
     longitude need trig functions. *)
  let base = f.theta +. offset and q = f.semi_arc in
  let sb = sin base and cb = cos base in
  let rec solve i lo hi t =
    let tt = t *. t in
    let inv = 1. /. (1. +. tt) in
    let s = 2. *. t *. inv and c = (1. -. tt) *. inv in
    let sn = if n = 1 then s else 2. *. s *. c
    and cn = if n = 1 then c else 1. -. (2. *. s *. s) in
    let y = (sb *. cn) +. (cb *. sn) and x = (cb *. cn) -. (sb *. sn) in
    let sin3 = s *. (3. -. (4. *. s *. s)) and cos3 = c *. (1. -. (4. *. s *. s)) in
    let r =
      if sin3 *. q *. y > 0.99 then
        (* Near grazing, both sines round to one. Recover their deficits
         from the cosines and the angular distance to the polar circle. *)
        let diff =
          f.semi_arc_deficit
          +. (abs_float q *. x *. x /. (1. +. abs_float y))
          -. (cos3 *. cos3 /. (1. +. abs_float sin3))
        in
        if sin3 < 0. then -.diff else diff
      else sin3 -. (q *. y)
    in
    let derivative = ((3. *. cos3) -. (float n *. q *. x)) *. 2. *. inv in
    let correction = r /. derivative in
    if abs_float correction < 3e-16 || r = 0. || i = 64 then lon y (f.ce *. x)
    else
      let lo = if r < 0. then t else lo and hi = if r < 0. then hi else t in
      let next = t -. correction in
      solve (i + 1) lo hi (if i < 12 && next > lo && next < hi then next else (lo +. hi) *. 0.5)
  in
  let limit =
    0.2679491924311227
    (* tan(pi/12) *)
  in
  solve 0 (-.limit) limit 0.

let projected_quadrants f ~asc ~mc ~reversed (system : system) =
  (* Project symmetric house planes directly. u,v are the equatorial
     components before rotation by ARMC; w is the scaled pole tangent.
     Their common length cancels in atan2. *)
  let v, w = if system = `campanus then (cos f.phi, sin f.phi) else (1., f.tp) in
  let project u v w =
    let x = (f.cos_theta *. u) -. (f.sin_theta *. v)
    and y = (f.sin_theta *. u) +. (f.cos_theta *. v) in
    let h = lon y ((f.ce *. x) -. (f.se *. w)) in
    if reversed then opposite h else h
  in
  let v2 = sqrt_three *. v and w2 = sqrt_three *. w in
  quadrants asc mc (project sqrt_three v w) (project 1. v2 w2) (project (-1.) v2 w2)
    (project (-.sqrt_three) v w)

let divide (f : frame) requested =
  let mc = f.angles.midheaven and raw = f.angles.ascendant in
  let reversed = wrap (raw -. mc) > 180. in
  let asc = if reversed then opposite raw else raw in
  let system = match requested with (`placidus | `koch) when f.polar -> `porphyry | s -> s in
  let decreasing = reversed && (system = `campanus || system = `regiomontanus) in
  let midheaven = if decreasing then opposite mc else mc in
  let circle start =
    let offset d = wrap (start +. d) in
    quadrants start (offset (-90.)) (offset (-60.)) (offset (-30.)) (offset 30.) (offset 60.)
  in
  let d30 = 30. *. rad and d60 = 60. *. rad in
  let cusps =
    match system with
    | `equal -> circle asc
    | `whole_sign -> circle (30. *. floor (asc /. 30.))
    | `porphyry ->
        let q = wrap (asc -. mc) /. 3. and r = wrap (opposite mc -. asc) /. 3. in
        quadrants asc mc
          (wrap (mc +. q))
          (wrap (mc +. (2. *. q)))
          (wrap (asc +. r))
          (wrap (asc +. (2. *. r)))
    | `koch ->
        (* The ascensional difference at the meridian is asin(tan(latitude)
           tan(declination)); tan(declination) = tan(obliquity) sin(ARMC). *)
        let shift = asin (Angular_geometry.clamp_unit (f.semi_arc *. f.sin_theta)) /. 3. in
        let p offset =
          let t = f.theta +. offset in
          lon (sin t) ((f.ce *. cos t) -. (f.se *. f.tp))
        in
        quadrants asc mc
          (p (d30 -. (2. *. shift)))
          (p (d60 -. shift))
          (p ((2. *. d60) +. shift))
          (p ((5. *. d30) +. (2. *. shift)))
    | `regiomontanus | `campanus -> projected_quadrants f ~asc ~mc:midheaven ~reversed system
    | `placidus ->
        let cusp = placidus_cusp f in
        quadrants asc mc (cusp d30 1) (cusp d60 2) (cusp (2. *. d60) 2) (cusp (5. *. d30) 1)
  in
  let angles = if reversed then axes asc midheaven else f.angles in
  { requested; system; angles; cusps; decreasing }

let house_of d longitude =
  (* Only finite inputs subtract from themselves to yield zero. *)
  if longitude -. longitude <> 0. then invalid_arg "invalid ecliptic longitude";
  (* A negative sub-ULP remainder can round up to 360. Keep that value
     here: it orders just below the wrap rather than on the zero cusp. *)
  let p = Angular_geometry.ordered longitude in
  let c = d.cusps in
  (* Compare original longitudes, so subtracting the first cusp cannot round
     two adjacent representable longitudes onto the same boundary. *)
  let direction = if d.decreasing then -1. else 1. in
  if Array.length c <> 12 then invalid_arg "expected twelve cusps";
  let origin = direction *. Array.unsafe_get c 0 and target = direction *. p in
  let wrapped = target < origin in
  let lo = ref 1 and hi = ref 12 in
  while !lo < !hi do
    let mid = (!lo + !hi) / 2 in
    let cusp = direction *. Array.unsafe_get c mid in
    let before = if cusp >= origin <> wrapped then cusp <= target else wrapped in
    if before then lo := mid + 1 else hi := mid
  done;
  !lo

(* An ordered cyclic ring wraps once. Count strict rises and falls so adjacent
   coincident cusps do not determine the sense of the entire ring. *)
let of_cusps ~requested ~system ~angles cusps =
  if Array.length cusps <> 12 then invalid_arg "expected twelve cusps";
  let rises = ref 0 and falls = ref 0 in
  Array.iteri
    (fun i a ->
      if not (a >= 0. && a < 360.) then invalid_arg "invalid cusp longitude";
      let b = cusps.((i + 1) mod 12) in
      if b > a then incr rises else if b < a then incr falls)
    cusps;
  let decreasing =
    match (!rises, !falls) with
    | 1, 1 ->
        (* Two distinct cusps leave both cyclic orders possible. The
           projected polar axes preserve the sense used by divide. *)
        (system = `campanus || system = `regiomontanus)
        && wrap (angles.ascendant -. angles.midheaven) > 180.
    | 1, _ -> true
    | _, 1 -> false
    | _ -> invalid_arg "expected an ordered cusp ring"
  in
  { requested; system; angles; cusps; decreasing }

let map_systems f =
  let apply s = (f s [@u]) in
  [|
    apply `equal;
    apply `whole_sign;
    apply `porphyry;
    apply `placidus;
    apply `koch;
    apply `regiomontanus;
    apply `campanus;
  |]

let systems () = map_systems (fun[@u] s -> s)
let all frame = map_systems (fun[@u] s -> divide frame s)

let cusp_width d house =
  if house < 1 || house > 12 || Array.length d.cusps <> 12 then
    invalid_arg "expected house 1 through 12";
  let a = d.cusps.(house - 1) and b = d.cusps.(house mod 12) in
  wrap (if d.decreasing then a -. b else b -. a)

let shift_angles a arc = axes (wrap (a.ascendant +. arc)) (wrap (a.midheaven +. arc))
let frame_angles (f : frame) = f.angles

let copy_division d =
  { d with angles = axes d.angles.ascendant d.angles.midheaven; cusps = Array.copy d.cusps }

(* Sidereal angle at which a given ecliptic longitude rises on the eastern horizon. *)
let rising_armc ~latitude ~obliquity longitude =
  let l = longitude *. rad and e = obliquity *. rad in
  let sl = sin l in
  let sd = sl *. sin e in
  (atan2 (sl *. cos e) (cos l)
  -. acos (-.tan (latitude *. rad) *. sd /. sqrt (1. -. (sd *. sd))))
  /. rad

type axis = [ `ascendant | `midheaven | `descendant | `imumCoeli ]

let axis_longitude axis a =
  match axis with
  | `ascendant -> a.ascendant
  | `midheaven -> a.midheaven
  | `descendant -> a.descendant
  | `imumCoeli -> a.imum_coeli

let axis_at axis ~latitude ~longitude ut =
  match axis with
  | `ascendant | `descendant -> axis_longitude axis (angles ~latitude ~longitude ut)
  | `midheaven | `imumCoeli ->
      validate_site ~latitude ~longitude ut;
      let theta = wrap (Time.greenwich_mean_sidereal_time ut +. longitude) *. rad in
      let mc =
        lon (sin theta) (cos (Frames.mean_obliquity (Time.to_tt ut) *. rad) *. cos theta)
      in
      if axis = `midheaven then mc else opposite mc

(* A level is a directed ray. Its cross product with the unnormalised
   axis vanishes twice per rotation; the dot product selects the right ray.
   Keeping the vector unnormalised also handles polar reversals. *)
let axis_level axis ~latitude level =
  let base = match axis with `descendant | `imumCoeli -> opposite level | _ -> level in
  let meridian = match axis with `midheaven | `imumCoeli -> true | _ -> false in
  let l = base *. rad and tp = tan (latitude *. rad) in
  let cl = cos l and sl = sin l in
  fun obliquity ->
    let e = obliquity *. rad in
    let ce = cos e in
    (* residual = a cos(theta) + b sin(theta) + k *)
    let a, b, k =
      if meridian then (-.ce *. sl, cl, 0.) else (cl, ce *. sl, sin e *. tp *. sl)
    in
    (a, b, k)
