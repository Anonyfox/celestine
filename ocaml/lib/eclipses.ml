(* Eclipses, global: greatest eclipse, type, gamma and magnitudes in the definitions of NASA's Five
   Millennium Canons. Spec: formal/Spec/Eclipses.lean (Spec.Eclipses), on the positions of
   Spec.Ephemeris and Spec.Moon and the root kernel of Spec.Search. Inputs: the Canon's shadow
   conventions (inputs/observation.ml). Times: TT Julian Dates.

   Geometry in the true equator and equinox of date, unit = Earth's equatorial radius, geocentric
   apparent Sun s and Moon m with their rates. The shadow axis runs along u = (s − m)/|s − m|
   through the Moon (solar) or along s through the Earth (lunar); ρ = |m − (m·u) u| is the distance
   of the Earth's centre from it (solar) or of the Moon from it (lunar), and greatest eclipse is
   the minimum of ρ², the root of its analytic rate (Spec.Eclipses.axis_distance_sq,
   axis_distance_rate). *)

module I = Celestine_inputs.Observation

let deg = Float.pi /. 180.0
let er_km = I.wgs84_a_m /. 1000.0
let au_er = I.au_m /. I.wgs84_a_m
let kp = I.eclipse_k_penumbra
let ku = I.eclipse_k_umbra
let rs = I.eclipse_sun_radius_km /. er_km
let polar2 = let f = 1.0 /. I.wgs84_inverse_flattening in (1.0 -. f) *. (1.0 -. f)

(** Geocentric apparent states of the Sun and the Moon in the true equator of date (Earth radii,
    Earth radii per day): [| s; ṡ; m; ṁ |] as 12 floats. *)
let states jd =
  let n = Ephemeris.nutation_at jd in
  let eps = (Frames.mean_obliquity_t (Ephemeris.centuries jd) +. n.(1)) *. deg and dpsi = n.(0) *. deg in
  let cp = Float.cos dpsi and sp = Float.sin dpsi and ce = Float.cos eps and se = Float.sin eps in
  let out = Array.create_float 12 in
  let put o (g : float array) =
    for k = 0 to 1 do
      let x = g.(3 * k) and y = g.((3 * k) + 1) and z = g.((3 * k) + 2) in
      let x1 = (x *. cp) -. (y *. sp) and y1 = (x *. sp) +. (y *. cp) in
      out.(o + (3 * k)) <- x1 *. au_er;
      out.(o + (3 * k) + 1) <- ((y1 *. ce) -. (z *. se)) *. au_er;
      out.(o + (3 * k) + 2) <- ((y1 *. se) +. (z *. ce)) *. au_er
    done in
  put 0 (Ephemeris.state_of_date Ephemeris.Sun jd);
  put 6 (Ephemeris.state_of_date Ephemeris.Moon jd);
  out

let dot (a : float array) i (b : float array) j = (a.(i) *. b.(j)) +. (a.(i + 1) *. b.(j + 1)) +. (a.(i + 2) *. b.(j + 2))

(** ρ² and its rate for the solar ([solar] true) or lunar axis. With δ the axis vector (s − m or
    s), u = δ/|δ|, u̇ = (δ̇ − (δ̇·u) u)/|δ|: ρ² = |m|² − (m·u)², (ρ²)′ = 2 m·ṁ − 2 (m·u)(ṁ·u + m·u̇). *)
let axis solar (v : float array) =
  let d = if solar then [| v.(0) -. v.(6); v.(1) -. v.(7); v.(2) -. v.(8); v.(3) -. v.(9); v.(4) -. v.(10); v.(5) -. v.(11) |]
    else Array.sub v 0 6 in
  let n = Float.sqrt (dot d 0 d 0) in
  let u = [| d.(0) /. n; d.(1) /. n; d.(2) /. n |] in
  let dd = dot d 3 u 0 in
  let ud = [| (d.(3) -. (dd *. u.(0))) /. n; (d.(4) -. (dd *. u.(1))) /. n; (d.(5) -. (dd *. u.(2))) /. n |] in
  let mu = dot v 6 u 0 in
  let rho2 = dot v 6 v 6 -. (mu *. mu) in
  let rate = (2.0 *. dot v 6 v 9) -. (2.0 *. mu *. (dot v 9 u 0 +. dot v 6 ud 0)) in
  (rho2, rate, u, n, mu)

(** Greatest eclipse near a syzygy [t]: the root of (ρ²)′ in [t − 0.4, t + 0.4] (one minimum:
    the Moon crosses the axis once in a day), NaN if none. *)
let greatest solar t =
  let f tt (smp : Search.sample) =
    let (_, rate, _, _, _) = axis solar (states tt) in
    smp.value <- rate; smp.rate <- 0.0 in
  let ev = Search.roots ~f ~t0:(t -. 0.4) ~t1:(t +. 0.4) ~step:0.8 ~tol:1e-7 in
  let best = ref Float.nan in
  Array.iteri (fun k x -> if ev.directions.(k) > 0 then best := x) ev.times;
  !best

type eclipse = {
  e_solar : bool;
  e_jd : float;
  e_type : int;  (** solar: 0 total, 1 annular, 2 hybrid, 3 partial; lunar: 0 total, 1 partial, 2 penumbral *)
  e_central : bool;
  e_gamma : float;
  e_magnitude : float;
  e_umbral : float;
  e_penumbral : float;
}

(** Shadow geometry of the solar axis at [t]: fundamental-plane coordinates of the Earth's centre
    relative to the axis (x along the equator's projection, y towards the projected north pole),
    the cones' tangents f₁ f₂ and radii l₁ l₂ in the fundamental plane, and the projected
    ellipsoid x² + y²/b² ≤ 1 (Canon, sec. 1.3). *)
let solar_geometry t =
  let v = states t in
  let (rho2, _, u, dist, z) = axis true v in
  let px = v.(6) -. (z *. u.(0)) and py = v.(7) -. (z *. u.(1)) and pz = v.(8) -. (z *. u.(2)) in
  let c = Float.sqrt (1.0 -. (u.(2) *. u.(2))) in
  let y = pz /. c and x = ((py *. u.(0)) -. (px *. u.(1))) /. c in
  let b2 = 1.0 -. ((1.0 -. polar2) *. (1.0 -. (u.(2) *. u.(2)))) in
  let q = 1.0 +. (((1.0 /. polar2) -. 1.0) *. u.(2) *. u.(2)) in
  let z0 = -.((1.0 /. polar2) -. 1.0) *. pz *. u.(2) /. q in
  let inside = 1.0 -. (x *. x) -. (y *. y /. b2) in
  let h = Float.sqrt (Float.max 0.0 inside /. q) in
  let f1 = (rs +. kp) /. Float.sqrt ((dist *. dist) -. ((rs +. kp) *. (rs +. kp)))
  and f2 = (rs -. ku) /. Float.sqrt ((dist *. dist) -. ((rs -. ku) *. (rs -. ku))) in
  let l1 = (z *. f1) +. (kp *. Float.sqrt (1.0 +. (f1 *. f1))) and l2 = (z *. f2) -. (ku *. Float.sqrt (1.0 +. (f2 *. f2))) in
  (Float.sqrt rho2, x, y, b2, z0, h, inside, f1, f2, l1, l2)

let solar_at t =
  let (rho, x, y, b2, z0, h, inside, f1, f2, l1, l2) = solar_geometry t in
  let central = inside >= 0.0 in
  (* the surface point nearest the axis: on it (central), or the closest point of the projected
     ellipsoid (Lagrange multiplier μ: (x/(1+μ))² + b² (y/(b²+μ))² = 1, by bisection) *)
  let (m, zs) =
    if central then (0.0, z0 +. h)
    else begin
      let lo = ref 0.0 and hi = ref 4.0 in
      for _ = 1 to 52 do
        let mu = 0.5 *. (!lo +. !hi) in
        let a = x /. (1.0 +. mu) and b = b2 *. y /. (b2 +. mu) in
        if (a *. a) +. (b *. b /. b2) > 1.0 then lo := mu else hi := mu
      done;
      let xe = x /. (1.0 +. !hi) and ye = b2 *. y /. (b2 +. !hi) in
      (Float.sqrt (((x -. xe) *. (x -. xe)) +. ((y -. ye) *. (y -. ye))), z0 *. b2 /. (b2 +. !hi))
    end in
  let big_l1 = l1 -. (zs *. f1) and big_l2 = l2 -. (zs *. f2) in
  if m >= big_l1 then None
  else begin
    let ty = ref (if central || m < Float.abs big_l2 then (if big_l2 < 0.0 then 0 else 1) else 3) in
    if central then
      (* hybrid: the umbra's sign differs where the axis leaves the Earth (the ends of the path) *)
      List.iter (fun dir ->
        let g tt (smp : Search.sample) = let (_, _, _, _, _, _, ins, _, _, _, _) = solar_geometry tt in smp.value <- ins; smp.rate <- 0.0 in
        let a, b = if dir < 0.0 then (t -. 0.3, t) else (t, t +. 0.3) in
        let ev = Search.roots ~f:g ~t0:a ~t1:b ~step:0.3 ~tol:1e-6 in
        Array.iter (fun te ->
          let (_, _, _, _, z0e, _, _, _, f2e, _, l2e) = solar_geometry te in
          if (l2e -. (z0e *. f2e) < 0.0) <> (big_l2 < 0.0) then ty := 2) ev.times) [ -1.0; 1.0 ];
    Some { e_solar = true; e_jd = t; e_type = !ty; e_central = central;
           e_gamma = Float.copy_sign rho y;
           e_magnitude = (if central then (big_l1 -. big_l2) /. (big_l1 +. big_l2) else (big_l1 -. m) /. (big_l1 +. big_l2));
           e_umbral = Float.nan; e_penumbral = Float.nan }
  end

(** Lunar magnitudes at [t] (Canon, sec. 2.3): umbral and penumbral radii 1.01 π☾ ∓ s☉ + π☉ seen
    from the Earth's centre, the Moon's semidiameter, and its distance from the axis. *)
let lunar_at t =
  let v = states t in
  let (rho2, _, u, _, _) = axis false v in
  let r = Float.sqrt (dot v 6 v 6) and s = Float.sqrt (dot v 0 v 0) in
  let pm = Float.asin (1.0 /. r) and ss = Float.asin (rs /. s) and ps = Float.asin (1.0 /. s) and sm = Float.asin (kp /. r) in
  let sep = Float.asin (Float.sqrt rho2 /. r) in
  let k = I.eclipse_shadow_enlargement in
  let umbral = ((k *. pm) -. ss +. ps +. sm -. sep) /. (2.0 *. sm) and penumbral = ((k *. pm) +. ss +. ps +. sm -. sep) /. (2.0 *. sm) in
  if penumbral <= 0.0 then None
  else begin
    let ty = if umbral >= 1.0 then 0 else if umbral > 0.0 then 1 else 2 in
    (* gamma: signed by the Moon's position north or south of the axis, in the plane through the
       Earth's centre normal to the axis *)
    let pz = v.(8) -. (dot v 6 u 0 *. u.(2)) in
    Some { e_solar = false; e_jd = t; e_type = ty; e_central = false; e_gamma = Float.copy_sign (Float.sqrt rho2) pz;
           e_magnitude = (if ty = 2 then penumbral else umbral); e_umbral = umbral; e_penumbral = penumbral }
  end

(** Eclipses with greatest eclipse in [t0, t1]: for each new (solar) and full (lunar) moon, the
    minimum of ρ², then the Canon's test; syzygies with |β☾| > 1.8° cannot eclipse (the largest
    shadow, the lunar penumbra, reaches 1.6° from the axis). *)
let find t0 t1 ~solar ~lunar =
  let angles = (if solar then [ 0.0 ] else []) @ (if lunar then [ 180.0 ] else []) in
  let ev = Events.lunar_phases (t0 -. 0.5) (t1 +. 0.5) (Array.of_list angles) ~nutation:false in
  let out = ref [] in
  Array.iteri (fun k ts ->
    let is_solar = Array.of_list angles |> fun a -> a.(ev.targets.(k)) = 0.0 in
    let lat = (Ephemeris.position ~speed:false Ephemeris.Moon ts).latitude in
    if Float.abs lat <= 1.8 then begin
      let t = greatest is_solar ts in
      if (not (Float.is_nan t)) && t >= t0 && t <= t1 then
        match (if is_solar then solar_at t else lunar_at t) with Some e -> out := e :: !out | None -> ()
    end) ev.times;
  Array.of_list (List.rev !out)

let find_at t0 t1 solar lunar = find t0 t1 ~solar ~lunar

(* ---- local circumstances ---- *)

(** Topocentric apparent Sun and Moon for an observer at [t] (true equator of date): unit
    directions a, b with rates, the distances in Earth radii and their rates:
    [| a; ȧ; b; ḃ; |S|; |M|; |S|′; |M|′ |]. *)
let topo (ob : Observe.observer) t =
  let st = Observe.site t ob in
  let unit (v : float array) =
    let n = Float.sqrt ((v.(0) *. v.(0)) +. (v.(1) *. v.(1)) +. (v.(2) *. v.(2))) in
    let x = v.(0) /. n and y = v.(1) /. n and z = v.(2) /. n in
    let d = ((v.(3) *. x) +. (v.(4) *. y) +. (v.(5) *. z)) in
    ([| x; y; z; (v.(3) -. (d *. x)) /. n; (v.(4) -. (d *. y)) /. n; (v.(5) -. (d *. z)) /. n |], v.(6)) in
  let vs = Observe.topocentric_state st Ephemeris.Sun and vm = Observe.topocentric_state st Ephemeris.Moon in
  let rate (v : float array) = ((v.(0) *. v.(3)) +. (v.(1) *. v.(4)) +. (v.(2) *. v.(5))) /. v.(6) in
  let (a, rs_au) = unit vs and (b, rm_au) = unit vm in
  Array.concat [ a; b; [| rs_au *. au_er; rm_au *. au_er; rate vs *. au_er; rate vm *. au_er |] ]

(** |â × b̂|² = sin² of the separation, and its rate (smooth through a central pass). *)
let sin2_sep (v : float array) =
  let cx = (v.(1) *. v.(8)) -. (v.(2) *. v.(7)) and cy = (v.(2) *. v.(6)) -. (v.(0) *. v.(8)) and cz = (v.(0) *. v.(7)) -. (v.(1) *. v.(6)) in
  (* (a × b)′ = ȧ × b + a × ḃ *)
  let dx = (v.(4) *. v.(8)) -. (v.(5) *. v.(7)) +. (v.(1) *. v.(11)) -. (v.(2) *. v.(10))
  and dy = (v.(5) *. v.(6)) -. (v.(3) *. v.(8)) +. (v.(2) *. v.(9)) -. (v.(0) *. v.(11))
  and dz = (v.(3) *. v.(7)) -. (v.(4) *. v.(6)) +. (v.(0) *. v.(10)) -. (v.(1) *. v.(9)) in
  ((cx *. cx) +. (cy *. cy) +. (cz *. cz), 2.0 *. ((cx *. dx) +. (cy *. dy) +. (cz *. dz)))

let separation (v : float array) =
  let cx = (v.(1) *. v.(8)) -. (v.(2) *. v.(7)) and cy = (v.(2) *. v.(6)) -. (v.(0) *. v.(8)) and cz = (v.(0) *. v.(7)) -. (v.(1) *. v.(6)) in
  Float.atan2 (Float.sqrt ((cx *. cx) +. (cy *. cy) +. (cz *. cz))) ((v.(0) *. v.(6)) +. (v.(1) *. v.(7)) +. (v.(2) *. v.(8)))

(** The separation and its rate: θ = atan2(|c|, d), c = a × b, d = a·b, θ′ = (|c|′ d − |c| d′)/(|c|² + d²). *)
let separation_rate (v : float array) =
  let cx = (v.(1) *. v.(8)) -. (v.(2) *. v.(7)) and cy = (v.(2) *. v.(6)) -. (v.(0) *. v.(8)) and cz = (v.(0) *. v.(7)) -. (v.(1) *. v.(6)) in
  let ex = (v.(4) *. v.(8)) -. (v.(5) *. v.(7)) +. (v.(1) *. v.(11)) -. (v.(2) *. v.(10))
  and ey = (v.(5) *. v.(6)) -. (v.(3) *. v.(8)) +. (v.(2) *. v.(9)) -. (v.(0) *. v.(11))
  and ez = (v.(3) *. v.(7)) -. (v.(4) *. v.(6)) +. (v.(0) *. v.(10)) -. (v.(1) *. v.(9)) in
  let c = Float.sqrt ((cx *. cx) +. (cy *. cy) +. (cz *. cz)) in
  let d = (v.(0) *. v.(6)) +. (v.(1) *. v.(7)) +. (v.(2) *. v.(8)) in
  let dd = (v.(3) *. v.(6)) +. (v.(4) *. v.(7)) +. (v.(5) *. v.(8)) +. (v.(0) *. v.(9)) +. (v.(1) *. v.(10)) +. (v.(2) *. v.(11)) in
  let cd = if c > 0.0 then ((cx *. ex) +. (cy *. ey) +. (cz *. ez)) /. c else 0.0 in
  (Float.atan2 c d, ((cd *. d) -. (c *. dd)) /. ((c *. c) +. (d *. d)))

(* asin(k/r) and its rate for a distance r with rate r′ *)
let apparent_radius k r r' = let x = k /. r in (Float.asin x, -.x *. r' /. (r *. Float.sqrt (1.0 -. (x *. x))))

(* apparent radii (rad): the Sun, the Moon for the penumbra (contacts 1, 4) and the umbra (2, 3) *)
let radii (v : float array) = (Float.asin (rs /. v.(12)), Float.asin (kp /. v.(13)), Float.asin (ku /. v.(13)))

(** Area fraction of the Sun's disc (radius s) covered by the Moon's (radius m) at centre distance
    d: the lens of two discs ([Spec.Eclipses.lens_area_nonneg]). *)
let obscuration d s m =
  if d >= s +. m then 0.0
  else if d <= Float.abs (s -. m) then Float.min 1.0 ((m /. s) *. (m /. s))
  else begin
    let cl x = Float.max (-1.0) (Float.min 1.0 x) in
    let x = cl (((d *. d) +. (s *. s) -. (m *. m)) /. (2.0 *. d *. s)) and y = cl (((d *. d) +. (m *. m) -. (s *. s)) /. (2.0 *. d *. m)) in
    let area = (s *. s *. Float.acos x) +. (m *. m *. Float.acos y)
               -. (0.5 *. Float.sqrt (Float.max 0.0 ((-.d +. s +. m) *. (d +. s -. m) *. (d -. s +. m) *. (d +. s +. m)))) in
    Float.max 0.0 (Float.min 1.0 (area /. (Float.pi *. s *. s)))
  end

(** The single root of a function monotone on [a, b] from its value and exact rate ([g t] →
    (value, rate)): Newton steps kept inside the bracket, bisection when a step leaves it or fails
    to halve the residual; to 1e-8 day. NaN if the ends have one sign. *)
let newton_between g a b =
  let (fa, _) = g a and (fb, _) = g b in
  if Float.is_nan fa || Float.is_nan fb || (fa < 0.0) = (fb < 0.0) then Float.nan
  else begin
    let lo = ref a and hi = ref b and flo = ref fa in
    let x = ref (a -. (fa *. (b -. a) /. (fb -. fa))) in
    let last = ref infinity and fin = ref false in
    let n = ref 0 in
    while not !fin && !n < 60 do
      incr n;
      let (fx, rx) = g !x in
      if (fx < 0.0) = (!flo < 0.0) then (lo := !x; flo := fx) else hi := !x;
      let step = if rx <> 0.0 then fx /. rx else infinity in
      let nx = !x -. step in
      if Float.abs step < 1e-8 || !hi -. !lo < 1e-8 then (x := nx; fin := true)
      else if nx <= !lo || nx >= !hi || Float.abs fx > 0.5 *. !last then x := 0.5 *. (!lo +. !hi)
      else x := nx;
      last := Float.abs fx
    done;
    Float.max !lo (Float.min !hi !x)
  end

(** The single root of a function monotone on [a, b] (NaN if it keeps its sign). *)
let root_between g a b =
  let ev = Search.roots ~f:(fun t (smp : Search.sample) -> smp.value <- g t; smp.rate <- 0.0) ~t0:a ~t1:b ~step:(b -. a) ~tol:1e-7 in
  if Array.length ev.times > 0 then ev.times.(0) else Float.nan

(** Whether a body's centre is above the geometric horizon at some instant of [a, b]: at an end,
    or across a crossing inside (the rise/set search is complete). *)
let above b ob a e =
  (Observe.observe b a ob).altitude > 0.0 || (Observe.observe b e ob).altitude > 0.0
  || Array.length (Events.rise_set b ob (Observe.Altitude 0.0) a e).times > 0

type solar_local = {
  l_type : int;  (** 0 none, 1 partial, 2 annular, 3 total *)
  l_visible : bool;
  l_max : float;
  l_magnitude : float;
  l_obscuration : float;
  l_contacts : float array;  (** partial begin, central begin, central end, partial end (NaN if none) *)
}

(** Local circumstances of the solar eclipse near [t] (greatest eclipse, TT): the maximum is the
    deepest minimum of the separation within ±0.4 day (extrema of |â × b̂|², a minimum every pass),
    contacts where the separation equals s☉ + r☾ (partial) or |s☉ − r☾ᵤ| (central), one on each
    side of the maximum, where the separation is monotone. *)
let solar_local (ob : Observe.observer) t =
  let f tt (smp : Search.sample) = let (q, r) = sin2_sep (topo ob tt) in smp.value <- q; smp.rate <- r in
  let ex = Search.extrema ~f ~periodic:false ~t0:(t -. 0.4) ~t1:(t +. 0.4) ~step:0.05 ~tol:1e-7 in
  let best = ref Float.nan and bq = ref infinity in
  Array.iteri (fun k x -> if ex.directions.(k) > 0 then begin
    let (q, _) = sin2_sep (topo ob x) in if q < !bq then (bq := q; best := x) end) ex.times;
  (* the neighbouring maxima bound this pass *)
  let lo = ref (t -. 0.4) and hi = ref (t +. 0.4) in
  Array.iteri (fun k x -> if ex.directions.(k) < 0 then (if x < !best && x > !lo then lo := x; if x > !best && x < !hi then hi := x)) ex.times;
  let tm = !best in
  let v = topo ob tm in
  let d = separation v and (s, rp, ru) = radii v in
  let contact central tt =
    let w = topo ob tt in
    let (th, th') = separation_rate w in
    let (s, s') = apparent_radius rs w.(12) w.(14) in
    let (m, m') = apparent_radius (if central then ku else kp) w.(13) w.(15) in
    if central then (th -. Float.abs (s -. m), th' -. (Float.copy_sign 1.0 (s -. m) *. (s' -. m'))) else (th -. (s +. m), th' -. (s' +. m')) in
  let partial = contact false and central = contact true in
  let nan = Float.nan in
  if d >= s +. rp then { l_type = 0; l_visible = false; l_max = tm; l_magnitude = 0.0; l_obscuration = 0.0; l_contacts = [| nan; nan; nan; nan |] }
  else begin
    let p1 = newton_between partial !lo tm and p4 = newton_between partial tm !hi in
    let is_central = d < Float.abs (s -. ru) in
    let c2, c3 = if is_central then (newton_between central !lo tm, newton_between central tm !hi) else (nan, nan) in
    { l_type = (if is_central then (if ru >= s then 3 else 2) else 1);
      l_visible = above Ephemeris.Sun ob p1 p4;
      l_max = tm; l_magnitude = (s +. rp -. d) /. (2.0 *. s); l_obscuration = obscuration d s rp;
      l_contacts = [| p1; c2; c3; p4 |] }
  end

(** Canon lunar magnitudes (umbral, penumbral) and their exact rates at [t]: with ρ′ from
    [axis], r′ = m·ṁ/r, s′ = s·ṡ/s, every radius asin(k/r) differentiated ([apparent_radius]) and
    the separation asin(ρ/r). *)
let lunar_mags t =
  let v = states t in
  let (rho2, rho2', _, _, _) = axis false v in
  let r = Float.sqrt (dot v 6 v 6) and s = Float.sqrt (dot v 0 v 0) in
  let r' = dot v 6 v 9 /. r and s' = dot v 0 v 3 /. s in
  let rho = Float.sqrt rho2 in
  let rho' = rho2' /. (2.0 *. rho) in
  let (pm, pm') = apparent_radius 1.0 r r' and (sm, sm') = apparent_radius kp r r' in
  let (ss, ss') = apparent_radius rs s s' and (ps, ps') = apparent_radius 1.0 s s' in
  let x = rho /. r in
  let sep = Float.asin x and sep' = ((rho' /. r) -. (rho *. r' /. (r *. r))) /. Float.sqrt (1.0 -. (x *. x)) in
  let k = I.eclipse_shadow_enlargement in
  let mag sign = let num = (k *. pm) +. (sign *. ss) +. ps +. sm -. sep in
    let num' = (k *. pm') +. (sign *. ss') +. ps' +. sm' -. sep' in
    (num /. (2.0 *. sm), (num' /. (2.0 *. sm)) -. (num *. sm' /. (2.0 *. sm *. sm))) in
  (mag (-1.0), mag 1.0)

(** Lunar eclipse contacts (global; Canon magnitudes): P1, U1, U2, U3, U4, P4 around greatest
    eclipse [t] (NaN for phases that do not occur). Each magnitude is unimodal about [t] (it falls
    with the Moon's distance from the axis), so each level is crossed once on each side within
    ±0.3 day (the penumbral phase lasts under 6.5 h); refined by [newton_between]. *)
let lunar_contacts t =
  let g pen level tt = let (u, p) = lunar_mags tt in let (m, m') = if pen then p else u in (m -. level, m') in
  let pair pen level =
    if fst (g pen level t) <= 0.0 then (Float.nan, Float.nan)
    else (newton_between (g pen level) (t -. 0.3) t, newton_between (g pen level) t (t +. 0.3)) in
  let (p1, p4) = pair true 0.0 and (u1, u4) = pair false 0.0 and (u2, u3) = pair false 1.0 in
  [| p1; u1; u2; u3; u4; p4 |]

(* JS-facing entry points *)
let solar_local_at lat lon elev t = solar_local (Observe.observer_of lat lon elev) t
let above_at (i : int) lat lon elev a b = above (Array.unsafe_get Ephemeris.bodies i) (Observe.observer_of lat lon elev) a b
let lunar_contacts_at t = lunar_contacts t
