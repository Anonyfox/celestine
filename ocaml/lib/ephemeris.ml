(* Apparent geocentric positions in the mean ecliptic and equinox of date (optionally the true
   equinox). Spec: formal/Spec/Ephemeris.lean (Spec.Ephemeris). Heliocentric states come from the
   derived ephemeris (Ephemeris_eval, ephemeris_data.ml) in the J2000 ecliptic and are rotated into
   the frame of date by module 4's precession; input time is TT (= TDB within 1.7 ms).
   Light time: second-order step P − τṖ + τ²/2·(−μP/|P|³), certified against exact evaluation in
   the tests. Aberration: first order in Earth's velocity. Speed: analytic; the retrograde flag
   is the sign of x·ẏ − y·ẋ ([Spec.Ephemeris.retrograde_iff]). *)

type position = {
  longitude : float;
  latitude : float;
  distance : float;
  longitude_speed : float; [@mel.as "longitudeSpeed"]
  is_retrograde : bool; [@mel.as "isRetrograde"]
}

(* speed of light, AU/day (SI c, IAU 2012 au) *)
let c_au_day = 173.14463267424034
let rad_to_deg = 57.29577951308232

let j2000 = 2451545.0
let days_per_century = 36525.0

(** Julian centuries TT from J2000. *)
let centuries jd = (jd -. j2000) /. days_per_century

let in_domain (lo, hi) jd = let d = jd -. j2000 in d >= lo && d <= hi

(* The derived ephemeris is in the mean ecliptic and equinox of J2000; the frame of date follows
   by module 4's precession, M(T) = R3(−ψ̄)R1(φ̄)R3(γ̄) · (R3(−ψ̄₀)R1(φ̄₀)R3(γ̄₀))ᵀ, with Ṁ for the
   velocity. Row-major 3×3. *)
let arcsec_rad = Float.pi /. 648000.0
let poly_d (c : float array) t =
  let v = ref 0.0 and d = ref 0.0 in
  for i = Array.length c - 1 downto 0 do d := (!d *. t) +. !v; v := (!v *. t) +. Array.unsafe_get c i done;
  (!v *. arcsec_rad, !d *. arcsec_rad /. days_per_century)

(* R3(a)·X for a 3×3 row-major X, written into o (rows 0, 1 mix; row 2 copies) *)
let[@inline] r3x ca sa (x : float array) (o : float array) =
  for j = 0 to 2 do
    let x0 = Array.unsafe_get x j and x1 = Array.unsafe_get x (3 + j) in
    Array.unsafe_set o j ((ca *. x0) +. (sa *. x1));
    Array.unsafe_set o (3 + j) ((ca *. x1) -. (sa *. x0));
    Array.unsafe_set o (6 + j) (Array.unsafe_get x (6 + j))
  done

(* X·Jᵀ-free product o = X·J (J constant), 3×3 row-major *)
let[@inline] mulj (x : float array) (j : float array) (o : float array) =
  for r = 0 to 2 do
    let a = Array.unsafe_get x (3 * r) and b = Array.unsafe_get x ((3 * r) + 1) and c = Array.unsafe_get x ((3 * r) + 2) in
    for k = 0 to 2 do
      Array.unsafe_set o ((3 * r) + k)
        ((a *. Array.unsafe_get j k) +. (b *. Array.unsafe_get j (3 + k)) +. (c *. Array.unsafe_get j (6 + k)))
    done
  done

(* B·C = R1(φ)·R3(γ) and its partials ∂/∂φ, ∂/∂γ in closed form *)
let bc cb sb cc sc = [| cc; sc; 0.0; -.cb *. sc; cb *. cc; sb; sb *. sc; -.sb *. cc; cb |]
let bc_db cb sb cc sc = [| 0.0; 0.0; 0.0; sb *. sc; -.sb *. cc; cb; cb *. sc; -.cb *. cc; -.sb |]
let bc_dc cb sb cc sc = [| -.sc; cc; 0.0; -.cb *. cc; -.cb *. sc; 0.0; sb *. cc; sb *. sc; 0.0 |]

let j2000_t =
  let g, _ = poly_d Frames_data.fw_gamma 0.0 and p, _ = poly_d Frames_data.fw_phi 0.0 and q, _ = poly_d Frames_data.fw_psi 0.0 in
  let m = [| 0.0; 0.0; 0.0; 0.0; 0.0; 0.0; 0.0; 0.0; 0.0 |] in
  r3x (cos q) (-.sin q) (bc (cos p) (sin p) (cos g) (sin g)) m;
  [| m.(0); m.(3); m.(6); m.(1); m.(4); m.(7); m.(2); m.(5); m.(8) |]

(** J2000-ecliptic → date-frame rotation M = R3(−ψ̄)R1(φ̄)R3(γ̄)·M₀ᵀ and its rate Ṁ (per day). *)
let date_frame t =
  let g, gd = poly_d Frames_data.fw_gamma t and p, pd = poly_d Frames_data.fw_phi t and q, qd = poly_d Frames_data.fw_psi t in
  let cg = cos g and sg = sin g and cp = cos p and sp = sin p and cq = cos q and sq = -.sin q in
  let x = bc cp sp cg sg in
  let a = [| 0.0; 0.0; 0.0; 0.0; 0.0; 0.0; 0.0; 0.0; 0.0 |] and m = [| 0.0; 0.0; 0.0; 0.0; 0.0; 0.0; 0.0; 0.0; 0.0 |] and md = [| 0.0; 0.0; 0.0; 0.0; 0.0; 0.0; 0.0; 0.0; 0.0 |] in
  (* ∂/∂ψ: dR3(a)/da at a = −ψ, times −ψ̇ *)
  r3x cq sq x a;
  mulj a j2000_t m;
  let d = [| 0.0; 0.0; 0.0; 0.0; 0.0; 0.0; 0.0; 0.0; 0.0 |] in
  for j = 0 to 2 do
    let x0 = Array.unsafe_get x j and x1 = Array.unsafe_get x (3 + j) in
    Array.unsafe_set d j (-.qd *. ((-.sq *. x0) +. (cq *. x1)));
    Array.unsafe_set d (3 + j) (-.qd *. ((-.cq *. x0) -. (sq *. x1)))
  done;
  let t1 = [| 0.0; 0.0; 0.0; 0.0; 0.0; 0.0; 0.0; 0.0; 0.0 |] in
  r3x cq sq (bc_db cp sp cg sg) t1;
  let t2 = [| 0.0; 0.0; 0.0; 0.0; 0.0; 0.0; 0.0; 0.0; 0.0 |] in
  r3x cq sq (bc_dc cp sp cg sg) t2;
  for i = 0 to 8 do
    Array.unsafe_set d i (Array.unsafe_get d i +. (pd *. Array.unsafe_get t1 i) +. (gd *. Array.unsafe_get t2 i))
  done;
  mulj d j2000_t md;
  (m, md)

(** Earth's heliocentric J2000-ecliptic state at T. *)
let earth_state t (out : float array) = Ephemeris_eval.state Ephemeris_data.earth t out

(** Apparent position from the aberrated geocentric direction (x, y, z) and its rate in the
    inertial J2000 ecliptic: rotated into the frame of date, (M x, M ẋ + Ṁ x). Light time and
    aberration are applied before, in the inertial frame, so the frame's own motion during the
    light time never enters. *)
(** Nutation in longitude and obliquity (degrees) and their rates (degrees/day) at a TT Julian
    Date: module 4's series, carried in the ephemeris data and evaluated by the same series
    evaluator. [| Δψ; Δε; Δψ̇; Δε̇ |]. *)
let nutation_at jd =
  let n = Ephemeris_data.nutation in
  let v = [| 0.0; 0.0 |] and d = [| 0.0; 0.0 |] in
  Ephemeris_eval.components n.n_args n.n_kmax n.n_comps n.n_terms n.n_coef (centuries jd) v d;
  [| v.(0); v.(1); d.(0); d.(1) |]

(** Nutation in longitude (degrees) and its rate (degrees/day). *)
let nutation_lon jd = let n = nutation_at jd in (n.(0), n.(2))

let finish (m, md) jd dist x y z xd yd zd ~speed ~nutation =
  let rx = (m.(0) *. x) +. (m.(1) *. y) +. (m.(2) *. z) and ry = (m.(3) *. x) +. (m.(4) *. y) +. (m.(5) *. z)
  and rz = (m.(6) *. x) +. (m.(7) *. y) +. (m.(8) *. z) in
  let lon = Numerics.norm_deg (Float.atan2 ry rx *. rad_to_deg) in
  let lat = Float.atan2 rz (Float.sqrt ((rx *. rx) +. (ry *. ry))) *. rad_to_deg in
  let nut, nut_rate = if nutation then nutation_lon jd else (0.0, 0.0) in
  if not speed then
    { longitude = Numerics.norm_deg (lon +. nut); latitude = lat; distance = dist; longitude_speed = 0.0; is_retrograde = false }
  else begin
    let rxd = (m.(0) *. xd) +. (m.(1) *. yd) +. (m.(2) *. zd) +. (md.(0) *. x) +. (md.(1) *. y) +. (md.(2) *. z)
    and ryd = (m.(3) *. xd) +. (m.(4) *. yd) +. (m.(5) *. zd) +. (md.(3) *. x) +. (md.(4) *. y) +. (md.(5) *. z) in
    let cross = (rx *. ryd) -. (ry *. rxd) in
    let rate = cross /. ((rx *. rx) +. (ry *. ry)) *. rad_to_deg in
    let rate = rate +. nut_rate in
    { longitude = Numerics.norm_deg (lon +. nut); latitude = lat; distance = dist; longitude_speed = rate;
      is_retrograde = (if nutation then rate < 0.0 else cross < 0.0) }
  end

let gm_sun = 0.00029591220828411956

(** Inertial apparent geocentric vector of a heliocentric body [b] given Earth's state [e]:
    returns (dist, x, y, z, ẋ, ẏ, ż). *)
let geocentric (b : Ephemeris_types.body) t (e : float array) =
  let p = [| 0.0; 0.0; 0.0; 0.0; 0.0; 0.0 |] in
  Ephemeris_eval.state b t p;
  (* light time: two passes of the second-order step *)
  let r3 = let r = Float.sqrt ((p.(0) *. p.(0)) +. (p.(1) *. p.(1)) +. (p.(2) *. p.(2))) in r *. r *. r in
  let acc i = -.b.mu *. p.(i) /. r3 in
  let gx = ref (p.(0) -. e.(0)) and gy = ref (p.(1) -. e.(1)) and gz = ref (p.(2) -. e.(2)) in
  let tau = ref 0.0 in
  for _ = 1 to 2 do
    tau := Float.sqrt ((!gx *. !gx) +. (!gy *. !gy) +. (!gz *. !gz)) /. c_au_day;
    let back i = p.(i) -. (!tau *. p.(i + 3)) +. (0.5 *. !tau *. !tau *. acc i) in
    gx := back 0 -. e.(0); gy := back 1 -. e.(1); gz := back 2 -. e.(2)
  done;
  let dist = Float.sqrt ((!gx *. !gx) +. (!gy *. !gy) +. (!gz *. !gz)) in
  (* aberration: direction of g + |g|·v⊕/c *)
  let k = dist /. c_au_day in
  let x = !gx +. (k *. e.(3)) and y = !gy +. (k *. e.(4)) and z = !gz +. (k *. e.(5)) in
  (* ġ: body velocity at emission (with the light-time rate), minus Earth's, plus the aberration rate *)
  let re = Float.sqrt ((e.(0) *. e.(0)) +. (e.(1) *. e.(1)) +. (e.(2) *. e.(2))) in
  let ae i = -.gm_sun *. e.(i) /. (re *. re *. re) in
  let gd i = p.(3 + i) -. (!tau *. acc i) -. e.(3 + i) in
  let gd0 = gd 0 and gd1 = gd 1 and gd2 = gd 2 in
  let taud = ((!gx *. gd0) +. (!gy *. gd1) +. (!gz *. gd2)) /. (dist *. c_au_day) in
  let xd = gd0 -. (taud *. p.(3)) +. (k *. ae 0) +. (taud *. e.(3))
  and yd = gd1 -. (taud *. p.(4)) +. (k *. ae 1) +. (taud *. e.(4))
  and zd = gd2 -. (taud *. p.(5)) +. (k *. ae 2) +. (taud *. e.(5)) in
  (dist, x, y, z, xd, yd, zd)

(** Apparent geocentric position of a heliocentric body [b] given Earth's inertial state [e]. *)
let apparent fr (b : Ephemeris_types.body) jd (e : float array) ~speed ~nutation =
  let (dist, x, y, z, xd, yd, zd) = geocentric b (centuries jd) e in
  finish fr jd dist x y z xd yd zd ~speed ~nutation

(** Apparent geocentric Sun: −Earth (heliocentric origin), with aberration. *)
let sun_apparent fr jd (e : float array) ~speed ~nutation =
  let dist = Float.sqrt ((e.(0) *. e.(0)) +. (e.(1) *. e.(1)) +. (e.(2) *. e.(2))) in
  let k = dist /. c_au_day in
  let ae i = -.gm_sun *. e.(i) /. (dist *. dist *. dist) in
  finish fr jd dist (-.e.(0) +. (k *. e.(3))) (-.e.(1) +. (k *. e.(4))) (-.e.(2) +. (k *. e.(5)))
    (-.e.(3) +. (k *. ae 0)) (-.e.(4) +. (k *. ae 1)) (-.e.(5) +. (k *. ae 2)) ~speed ~nutation

(** Apparent geocentric Moon ([Spec.Moon] module doc): the Moon at t − τ seen from Earth at t plus
    annual aberration is G − τĠ to O(τ²) (τ ≈ 1.3 s), the two τ v⊕ terms cancelling. No Earth
    state is needed. *)
let moon_apparent fr jd ~speed ~nutation =
  let p = [| 0.0; 0.0; 0.0; 0.0; 0.0; 0.0 |] in
  Ephemeris_eval.state Ephemeris_data.moon (centuries jd) p;
  let dist = Float.sqrt ((p.(0) *. p.(0)) +. (p.(1) *. p.(1)) +. (p.(2) *. p.(2))) in
  let tau = dist /. c_au_day in
  finish fr jd dist (p.(0) -. (tau *. p.(3))) (p.(1) -. (tau *. p.(4))) (p.(2) -. (tau *. p.(5))) p.(3) p.(4) p.(5) ~speed ~nutation

(* ---- lunar points ([Spec.Moon]) ---- *)

(** True (osculating) ascending node and apogee of the Moon's geometric geocentric orbit, with
    exact rates: h = r × v, e = (v × h)/μ − r̂, ḣ = r × a, ė = (a × h + v × ḣ)/μ, a the Sun's tidal
    acceleration on the Earth–Moon pair ([Spec.Moon.momentum_rate], [eccentricity_rate]). Built in
    the inertial J2000 frame; h, e and their rates are then rotated into the frame of date
    (M x, M ẋ + Ṁ x), so no velocity of the rotating axes enters. Returns (node °, node °/day,
    apogee °, apogee °/day). *)
let true_points (m, md) t (e : float array) =
  let g = [| 0.0; 0.0; 0.0; 0.0; 0.0; 0.0 |] in
  Ephemeris_eval.state Ephemeris_data.moon t g;
  let mu = Ephemeris_data.moon.mu in
  let cross ax ay az bx by bz = ((ay *. bz) -. (az *. by), (az *. bx) -. (ax *. bz), (ax *. by) -. (ay *. bx)) in
  let rx = g.(0) and ry = g.(1) and rz = g.(2) and vx = g.(3) and vy = g.(4) and vz = g.(5) in
  let hx, hy, hz = cross rx ry rz vx vy vz in
  let rho = Float.sqrt ((rx *. rx) +. (ry *. ry) +. (rz *. rz)) in
  let cx, cy, cz = cross vx vy vz hx hy hz in
  let ex = (cx /. mu) -. (rx /. rho) and ey = (cy /. mu) -. (ry /. rho) and ez = (cz /. mu) -. (rz /. rho) in
  (* the Sun's tidal acceleration: S = −Earth (geocentric Sun) *)
  let sx = -.e.(0) and sy = -.e.(1) and sz = -.e.(2) in
  let dx = sx -. rx and dy = sy -. ry and dz = sz -. rz in
  let d3 = let d = Float.sqrt ((dx *. dx) +. (dy *. dy) +. (dz *. dz)) in d *. d *. d in
  let s3 = let s = Float.sqrt ((sx *. sx) +. (sy *. sy) +. (sz *. sz)) in s *. s *. s in
  let ax = gm_sun *. ((dx /. d3) -. (sx /. s3)) and ay = gm_sun *. ((dy /. d3) -. (sy /. s3))
  and az = gm_sun *. ((dz /. d3) -. (sz /. s3)) in
  let hdx, hdy, hdz = cross rx ry rz ax ay az in
  let p1x, p1y, p1z = cross ax ay az hx hy hz and p2x, p2y, p2z = cross vx vy vz hdx hdy hdz in
  let edx = (p1x +. p2x) /. mu and edy = (p1y +. p2y) /. mu and edz = (p1z +. p2z) /. mu in
  (* into the frame of date: rows 0 and 1 suffice for ecliptic longitudes *)
  let rot i x y z = (m.(3 * i) *. x) +. (m.((3 * i) + 1) *. y) +. (m.((3 * i) + 2) *. z) in
  let rotd i x y z xd yd zd = rot i xd yd zd +. (md.(3 * i) *. x) +. (md.((3 * i) + 1) *. y) +. (md.((3 * i) + 2) *. z) in
  let hX = rot 0 hx hy hz and hY = rot 1 hx hy hz in
  let hXd = rotd 0 hx hy hz hdx hdy hdz and hYd = rotd 1 hx hy hz hdx hdy hdz in
  let eX = rot 0 ex ey ez and eY = rot 1 ex ey ez in
  let eXd = rotd 0 ex ey ez edx edy edz and eYd = rotd 1 ex ey ez edx edy edz in
  (* node along ẑ × h = (−h_y, h_x, 0); apogee along −e *)
  let node = Float.atan2 hX (-.hY) *. rad_to_deg in
  let node_rate = ((hX *. hYd) -. (hY *. hXd)) /. ((hX *. hX) +. (hY *. hY)) *. rad_to_deg in
  let apo = Float.atan2 (-.eY) (-.eX) *. rad_to_deg in
  let apo_rate = ((eX *. eYd) -. (eY *. eXd)) /. ((eX *. eX) +. (eY *. eY)) *. rad_to_deg in
  (Numerics.norm_deg node, node_rate, Numerics.norm_deg apo, apo_rate)

(** A lunar point as a position: ecliptic longitude of date (plus nutation on request), latitude
    and distance 0, retrograde when the longitude decreases. *)
let point jd lon rate ~speed ~nutation =
  let nut, nut_rate = if nutation then nutation_lon jd else (0.0, 0.0) in
  let rate = rate +. nut_rate in
  { longitude = Numerics.norm_deg (lon +. nut); latitude = 0.0; distance = 0.0;
    longitude_speed = (if speed then rate else 0.0); is_retrograde = speed && rate < 0.0 }

type body =
  | Sun | Moon | Mercury | Venus | Mars | Jupiter | Saturn | Uranus | Neptune | Pluto
  | NorthNode | SouthNode | TrueNorthNode | TrueSouthNode | Lilith | TrueLilith
  | Chiron | Ceres | Pallas | Juno | Vesta

(** Series of a physical body (the Sun's is Earth's). *)
let data = function
  | Mercury -> Ephemeris_data.mercury | Venus -> Ephemeris_data.venus | Mars -> Ephemeris_data.mars
  | Jupiter -> Ephemeris_data.jupiter | Saturn -> Ephemeris_data.saturn | Uranus -> Ephemeris_data.uranus
  | Neptune -> Ephemeris_data.neptune | Pluto -> Ephemeris_data.pluto | Chiron -> Ephemeris_data.chiron
  | Ceres -> Ephemeris_data.ceres | Pallas -> Ephemeris_data.pallas | Juno -> Ephemeris_data.juno
  | Vesta -> Ephemeris_data.vesta | Sun -> Ephemeris_data.earth | Moon -> Ephemeris_data.moon
  | NorthNode | SouthNode | TrueNorthNode | TrueSouthNode | Lilith | TrueLilith -> invalid_arg "Ephemeris.data: a lunar point"

let domain = function
  | Chiron -> Ephemeris_data.chiron_domain | Ceres -> Ephemeris_data.ceres_domain
  | Pallas -> Ephemeris_data.pallas_domain | Juno -> Ephemeris_data.juno_domain
  | Vesta -> Ephemeris_data.vesta_domain | _ -> Ephemeris_data.earth_domain

let nan_position = { longitude = Float.nan; latitude = Float.nan; distance = Float.nan; longitude_speed = Float.nan; is_retrograde = false }

(** Lunar node and Lilith results in main's shapes, built directly (one object per call).
    Mean node Ω and mean apogee ϖ + 180° (ϖ = F + Ω − l): module 4's Delaunay polynomials, mean
    ecliptic and equinox of date ([Spec.Moon.mean_perigee]). True node and true apogee: each
    defining vector (the orbit normal's ecliptic projection, the eccentricity vector) carried in its
    own mean frame, S = z e^{−iφ̄}: the longitude is φ̄ + arg S ([Spec.Moon.node_on_ecliptic]; the
    apogee 180° beyond), the rate φ̄̇ + (S_x Ṡ_y − S_y Ṡ_x)/|S|² ([Spec.Ephemeris.longitude_rate]). *)
type node_result = {
  north_node : float; [@mel.as "northNode"]
  south_node : float; [@mel.as "southNode"]
  n_speed : float; [@mel.as "speed"]
  n_retrograde : bool; [@mel.as "isRetrograde"]
}
type apse_result = {
  a_longitude : float; [@mel.as "longitude"]
  a_speed : float; [@mel.as "speed"]
  a_retrograde : bool; [@mel.as "isRetrograde"]
}
let deg_of_arcsec = 1.0 /. 3600.0
let rate_of_arcsec = 1.0 /. 3600.0 /. days_per_century

(* φ̄ + arg S of a point series into [o]: o.(0) longitude °, o.(1) rate °/day ([o] also serves as
   the series' x, y, ẋ, ẏ buffer) *)
let point_into (v : Ephemeris_types.vec2) t base base_rate (o : float array) =
  Ephemeris_eval.vector2 v t o;
  let x = Array.unsafe_get o 0 and y = Array.unsafe_get o 1 in
  let rate = base_rate +. (((x *. Array.unsafe_get o 3) -. (y *. Array.unsafe_get o 2)) /. ((x *. x) +. (y *. y)) *. rad_to_deg) in
  Array.unsafe_set o 0 (Numerics.norm_deg (base +. (Float.atan2 y x *. rad_to_deg)));
  Array.unsafe_set o 1 rate

(* the mean perigee ϖ = F + Ω − l as one polynomial (arcsec in T), from module 4's coefficients *)
let perigee_poly =
  Array.init (Array.length Frames_data.arg_f) (fun i ->
    Frames_data.arg_f.(i) +. Frames_data.arg_om.(i) -. Frames_data.arg_l.(i))

let mean_node_of jd =
  let t = centuries jd in
  let c = Frames_data.arg_om in
  let v = ref 0.0 and d = ref 0.0 in
  for i = Array.length c - 1 downto 0 do d := (!d *. t) +. !v; v := (!v *. t) +. Array.unsafe_get c i done;
  let n = Numerics.norm_deg (!v *. deg_of_arcsec) and nd = !d *. rate_of_arcsec in
  { north_node = n; south_node = Numerics.norm_deg (n +. 180.0); n_speed = nd; n_retrograde = nd < 0.0 }
let true_node_of jd =
  let t = centuries jd in
  let c = Frames_data.arg_om in
  let v = ref 0.0 and d = ref 0.0 in
  for i = Array.length c - 1 downto 0 do d := (!d *. t) +. !v; v := (!v *. t) +. Array.unsafe_get c i done;
  let o = [| 0.0; 0.0; 0.0; 0.0 |] in
  point_into Ephemeris_data.moon_node t (!v *. deg_of_arcsec) (!d *. rate_of_arcsec) o;
  let n = Array.unsafe_get o 0 and nd = Array.unsafe_get o 1 in
  { north_node = n; south_node = Numerics.norm_deg (n +. 180.0); n_speed = nd; n_retrograde = nd < 0.0 }
let mean_lilith_of jd =
  let t = centuries jd in
  let c = perigee_poly in
  let v = ref 0.0 and d = ref 0.0 in
  for i = Array.length c - 1 downto 0 do d := (!d *. t) +. !v; v := (!v *. t) +. Array.unsafe_get c i done;
  let ad = !d *. rate_of_arcsec in
  { a_longitude = Numerics.norm_deg ((!v *. deg_of_arcsec) +. 180.0); a_speed = ad; a_retrograde = ad < 0.0 }
let true_lilith_of jd =
  let t = centuries jd in
  let c = perigee_poly in
  let v = ref 0.0 and d = ref 0.0 in
  for i = Array.length c - 1 downto 0 do d := (!d *. t) +. !v; v := (!v *. t) +. Array.unsafe_get c i done;
  let o = [| 0.0; 0.0; 0.0; 0.0 |] in
  point_into Ephemeris_data.moon_apse t ((!v *. deg_of_arcsec) +. 180.0) (!d *. rate_of_arcsec) o;
  let ad = Array.unsafe_get o 1 in
  { a_longitude = Array.unsafe_get o 0; a_speed = ad; a_retrograde = ad < 0.0 }

(* what a body needs beyond its own series: the frame of date (physical bodies) and Earth's state
   (everything but the Moon and the lunar points) *)
let is_point = function
  | NorthNode | SouthNode | TrueNorthNode | TrueSouthNode | Lilith | TrueLilith -> true
  | _ -> false
let needs_earth b = not (is_point b) && b <> Moon

(** One body at one date, given the frame of date and Earth's state where the body needs them. *)
let one fr jd (earth : float array) b ~speed ~nutation =
  if not (in_domain (domain b) jd) then nan_position
  else match b with
  | Moon -> moon_apparent fr jd ~speed ~nutation
  | Sun -> sun_apparent fr jd earth ~speed ~nutation
  | NorthNode -> let r = mean_node_of jd in point jd r.north_node r.n_speed ~speed ~nutation
  | SouthNode -> let r = mean_node_of jd in point jd r.south_node r.n_speed ~speed ~nutation
  | Lilith -> let r = mean_lilith_of jd in point jd r.a_longitude r.a_speed ~speed ~nutation
  | TrueNorthNode -> let r = true_node_of jd in point jd r.north_node r.n_speed ~speed ~nutation
  | TrueSouthNode -> let r = true_node_of jd in point jd r.south_node r.n_speed ~speed ~nutation
  | TrueLilith -> let r = true_lilith_of jd in point jd r.a_longitude r.a_speed ~speed ~nutation
  | _ -> apparent fr (data b) jd earth ~speed ~nutation

(** Inertial apparent geocentric vectors (AU, mean ecliptic and equinox of J2000; light time and
    annual aberration applied as in [one]) of a physical body and of the Sun at a TT Julian Date,
    sharing Earth's state: [| bx; by; bz; sx; sy; sz |], NaN outside either span. Angles between
    them are the angles of date (a rotation preserves them); for phases and separations. *)
let with_sun b jd =
  if not (in_domain (domain b) jd && in_domain (domain Sun) jd) then [| Float.nan; Float.nan; Float.nan; Float.nan; Float.nan; Float.nan |]
  else begin
    let t = centuries jd in
    let e = [| 0.0; 0.0; 0.0; 0.0; 0.0; 0.0 |] in
    earth_state t e;
    let dist = Float.sqrt ((e.(0) *. e.(0)) +. (e.(1) *. e.(1)) +. (e.(2) *. e.(2))) in
    let k = dist /. c_au_day in
    let sx = -.e.(0) +. (k *. e.(3)) and sy = -.e.(1) +. (k *. e.(4)) and sz = -.e.(2) +. (k *. e.(5)) in
    match b with
    | Sun -> [| sx; sy; sz; sx; sy; sz |]
    | Moon ->
      let p = [| 0.0; 0.0; 0.0; 0.0; 0.0; 0.0 |] in
      Ephemeris_eval.state Ephemeris_data.moon t p;
      let tau = Float.sqrt ((p.(0) *. p.(0)) +. (p.(1) *. p.(1)) +. (p.(2) *. p.(2))) /. c_au_day in
      [| p.(0) -. (tau *. p.(3)); p.(1) -. (tau *. p.(4)); p.(2) -. (tau *. p.(5)); sx; sy; sz |]
    | _ ->
      let (_, x, y, z, _, _, _) = geocentric (data b) t e in
      [| x; y; z; sx; sy; sz |]
  end

(** Apparent geocentric state of a physical body at a TT Julian Date in the mean ecliptic and
    equinox of date: [| x; y; z; ẋ; ẏ; ż |] (AU, AU/day), light time and annual aberration applied
    as in [one], rotated (M g, M ġ + Ṁ g). NaN outside the body's span. For topocentric rates. *)
let state_of_date b jd =
  if not (in_domain (domain b) jd) then [| Float.nan; Float.nan; Float.nan; Float.nan; Float.nan; Float.nan |]
  else begin
    let t = centuries jd in
    let (m, md) = date_frame t in
    let g = [| 0.0; 0.0; 0.0; 0.0; 0.0; 0.0 |] in
    (match b with
     | Moon ->
       Ephemeris_eval.state Ephemeris_data.moon t g;
       let tau = Float.sqrt ((g.(0) *. g.(0)) +. (g.(1) *. g.(1)) +. (g.(2) *. g.(2))) /. c_au_day in
       g.(0) <- g.(0) -. (tau *. g.(3)); g.(1) <- g.(1) -. (tau *. g.(4)); g.(2) <- g.(2) -. (tau *. g.(5))
     | _ ->
       let e = [| 0.0; 0.0; 0.0; 0.0; 0.0; 0.0 |] in
       earth_state t e;
       if b = Sun then begin
         let dist = Float.sqrt ((e.(0) *. e.(0)) +. (e.(1) *. e.(1)) +. (e.(2) *. e.(2))) in
         let k = dist /. c_au_day and r3 = dist *. dist *. dist in
         for i = 0 to 2 do
           g.(i) <- -.e.(i) +. (k *. e.(i + 3));
           g.(i + 3) <- -.e.(i + 3) +. (k *. (-.gm_sun *. e.(i) /. r3))
         done
       end else begin
         let (_, x, y, z, xd, yd, zd) = geocentric (data b) t e in
         g.(0) <- x; g.(1) <- y; g.(2) <- z; g.(3) <- xd; g.(4) <- yd; g.(5) <- zd
       end);
    let r i = (m.(3 * i) *. g.(0)) +. (m.((3 * i) + 1) *. g.(1)) +. (m.((3 * i) + 2) *. g.(2)) in
    let rd i = (m.(3 * i) *. g.(3)) +. (m.((3 * i) + 1) *. g.(4)) +. (m.((3 * i) + 2) *. g.(5))
               +. (md.(3 * i) *. g.(0)) +. (md.((3 * i) + 1) *. g.(1)) +. (md.((3 * i) + 2) *. g.(2)) in
    [| r 0; r 1; r 2; rd 0; rd 1; rd 2 |]
  end

let no_frame = ([||], [||])

(** Position of a body at a TT Julian Date (NaN fields outside the body's domain). *)
let position ?(speed = true) ?(nutation = false) b jd =
  let t = centuries jd in
  let fr = if is_point b then no_frame else date_frame t in
  let earth = [| 0.0; 0.0; 0.0; 0.0; 0.0; 0.0 |] in
  if needs_earth b then earth_state t earth;
  one fr jd earth b ~speed ~nutation

(** Several bodies at one date, sharing the frame of date and Earth's state. *)
let positions ?(speed = true) ?(nutation = false) (bs : body array) jd =
  let t = centuries jd in
  let fr = if Array.for_all is_point bs then no_frame else date_frame t in
  let earth = [| 0.0; 0.0; 0.0; 0.0; 0.0; 0.0 |] in
  if Array.exists needs_earth bs then earth_state t earth;
  (* a plain loop: Array.map's closure around [one] costs ≈ 3 µs per body in the JS build *)
  let n = Array.length bs in
  let out = Array.make n nan_position in
  for i = 0 to n - 1 do
    Array.unsafe_set out i (one fr jd earth (Array.unsafe_get bs i) ~speed ~nutation)
  done;
  out

(* JS-facing entry points (plain positional arguments; bodies by index in [bodies], main's order) *)




let bodies = [| Sun; Moon; Mercury; Venus; Mars; Jupiter; Saturn; Uranus; Neptune; Pluto; NorthNode; SouthNode;
                TrueNorthNode; TrueSouthNode; Lilith; TrueLilith; Chiron; Ceres; Pallas; Juno; Vesta |]
let body_names = [| "Sun"; "Moon"; "Mercury"; "Venus"; "Mars"; "Jupiter"; "Saturn"; "Uranus"; "Neptune"; "Pluto";
                    "NorthNode"; "SouthNode"; "TrueNorthNode"; "TrueSouthNode"; "Lilith"; "TrueLilith";
                    "Chiron"; "Ceres"; "Pallas"; "Juno"; "Vesta" |]
let position_at (i : int) jd speed nutation = position ~speed ~nutation (Array.unsafe_get bodies i) jd
let positions_at (is : int array) jd speed nutation = positions ~speed ~nutation (Array.map (fun i -> Array.unsafe_get bodies i) is) jd


(* ---- orbital helpers ---- *)

(** Physical body for heliocentric helpers: index into [bodies], or −1 for Earth (whose series is
    the Sun's entry). *)
let helio_body i = if i < 0 then Sun else Array.unsafe_get bodies i

(** Mean elements of a body's base orbit at T ([Spec.Orbit]), mean ecliptic and equinox of J2000:
    [| a (AU); e; i °; Ω °; ϖ °; λ °; n °/day |], angles in [0, 360). *)
let mean_elements (b : body) t =
  let d = data b in
  let v i = let c = d.el.(i) in let s = ref 0.0 in for j = Array.length c - 1 downto 0 do s := (!s *. t) +. c.(j) done; !s in
  let a = v 0 and h = v 1 and k = v 2 and p = v 3 and q = v 4 and l = v 5 in
  [| a; Float.sqrt ((h *. h) +. (k *. k)); 2.0 *. Float.atan (Float.sqrt ((p *. p) +. (q *. q))) *. rad_to_deg;
     Numerics.norm_deg (Float.atan2 p q *. rad_to_deg); Numerics.norm_deg (Float.atan2 h k *. rad_to_deg);
     Numerics.norm_deg (l *. rad_to_deg); Float.sqrt (d.mu /. (a *. a *. a)) *. rad_to_deg |]

(** Heliocentric geometric position [| longitude °; latitude °; distance AU |] of a physical body at
    T, in the mean ecliptic and equinox of date ([date]) or of J2000. *)
let heliocentric ~date (b : body) t =
  let s = [| 0.0; 0.0; 0.0; 0.0; 0.0; 0.0 |] in
  Ephemeris_eval.state (data b) t s;
  let x, y, z =
    if date then
      let (m, _) = date_frame t in
      ((m.(0) *. s.(0)) +. (m.(1) *. s.(1)) +. (m.(2) *. s.(2)), (m.(3) *. s.(0)) +. (m.(4) *. s.(1)) +. (m.(5) *. s.(2)),
       (m.(6) *. s.(0)) +. (m.(7) *. s.(1)) +. (m.(8) *. s.(2)))
    else (s.(0), s.(1), s.(2)) in
  [| Numerics.norm_deg (Float.atan2 y x *. rad_to_deg); Float.atan2 z (Float.sqrt ((x *. x) +. (y *. y))) *. rad_to_deg;
     Float.sqrt ((x *. x) +. (y *. y) +. (z *. z)) |]

(** Kepler's equation E − e sin E = M by the certified solver of [Spec.Orbit] (its equinoctial form
    with h = 0, k = e), with the true anomaly ν = 2 atan2(√(1+e) sin(E/2), √(1−e) cos(E/2)) and the
    radius ratio r/a = 1 − e cos E: [| E °; ν °; r/a |]. *)
let kepler_anomalies m_deg e =
  let ea = Celestine_core.Orbit.eccentric_longitude (m_deg /. rad_to_deg) 0.0 e 8 in
  let h = ea /. 2.0 in
  [| ea *. rad_to_deg;
     2.0 *. Float.atan2 (Float.sqrt (1.0 +. e) *. Float.sin h) (Float.sqrt (1.0 -. e) *. Float.cos h) *. rad_to_deg;
     1.0 -. (e *. Float.cos ea) |]

(** The Moon's mean arguments of module 4 (degrees in [0, 360), mean ecliptic and equinox of date):
    [| L = F + Ω; D; l′; l; F; Ω; ϖ = F + Ω − l |]. *)
let lunar_arguments t =
  let v c = let s = ref 0.0 in for j = Array.length c - 1 downto 0 do s := (!s *. t) +. Array.unsafe_get c j done; !s /. 3600.0 in
  let f = v Frames_data.arg_f and o = v Frames_data.arg_om and l = v Frames_data.arg_l in
  Array.map Numerics.norm_deg [| f +. o; v Frames_data.arg_d; v Frames_data.arg_lp; l; f; o; f +. o -. l |]

let mean_elements_at (i : int) jd = mean_elements (helio_body i) (centuries jd)
let heliocentric_at (i : int) date jd = heliocentric ~date (helio_body i) (centuries jd)
let lunar_arguments_at jd = lunar_arguments (centuries jd)
let domain_at (i : int) = let lo, hi = domain (helio_body i) in [| j2000 +. lo; j2000 +. hi |]
