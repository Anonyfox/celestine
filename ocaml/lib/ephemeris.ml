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

let in_domain (lo, hi) jd = let d = jd -. 2451545.0 in d >= lo && d <= hi

(* The derived ephemeris is in the mean ecliptic and equinox of J2000; the frame of date follows
   by module 4's precession, M(T) = R3(−ψ̄)R1(φ̄)R3(γ̄) · (R3(−ψ̄₀)R1(φ̄₀)R3(γ̄₀))ᵀ, with Ṁ for the
   velocity. Row-major 3×3. *)
let arcsec_rad = Float.pi /. 648000.0
let poly_d (c : float array) t =
  let v = ref 0.0 and d = ref 0.0 in
  for i = Array.length c - 1 downto 0 do d := (!d *. t) +. !v; v := (!v *. t) +. Array.unsafe_get c i done;
  (!v *. arcsec_rad, !d *. arcsec_rad /. 36525.0)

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
  let m = Array.make 9 0.0 in
  r3x (cos q) (-.sin q) (bc (cos p) (sin p) (cos g) (sin g)) m;
  [| m.(0); m.(3); m.(6); m.(1); m.(4); m.(7); m.(2); m.(5); m.(8) |]

(** J2000-ecliptic → date-frame rotation M = R3(−ψ̄)R1(φ̄)R3(γ̄)·M₀ᵀ and its rate Ṁ (per day). *)
let date_frame t =
  let g, gd = poly_d Frames_data.fw_gamma t and p, pd = poly_d Frames_data.fw_phi t and q, qd = poly_d Frames_data.fw_psi t in
  let cg = cos g and sg = sin g and cp = cos p and sp = sin p and cq = cos q and sq = -.sin q in
  let x = bc cp sp cg sg in
  let a = Array.make 9 0.0 and m = Array.make 9 0.0 and md = Array.make 9 0.0 in
  (* ∂/∂ψ: dR3(a)/da at a = −ψ, times −ψ̇ *)
  r3x cq sq x a;
  mulj a j2000_t m;
  let d = Array.make 9 0.0 in
  for j = 0 to 2 do
    let x0 = Array.unsafe_get x j and x1 = Array.unsafe_get x (3 + j) in
    Array.unsafe_set d j (-.qd *. ((-.sq *. x0) +. (cq *. x1)));
    Array.unsafe_set d (3 + j) (-.qd *. ((-.cq *. x0) -. (sq *. x1)))
  done;
  let t1 = Array.make 9 0.0 in
  r3x cq sq (bc_db cp sp cg sg) t1;
  let t2 = Array.make 9 0.0 in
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
(** Nutation in longitude (degrees) and its rate (degrees/day) at a TT Julian Date: module 4's
    series, carried in the ephemeris data and evaluated by the same series evaluator. *)
let nutation_lon jd =
  let n = Ephemeris_data.nutation in
  let v = Array.make 1 0.0 and d = Array.make 1 0.0 in
  Ephemeris_eval.components n.n_args n.n_kmax n.n_comps ((jd -. 2451545.0) /. 36525.0) v d;
  (v.(0), d.(0))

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
  let p = Array.make 6 0.0 in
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
  let (dist, x, y, z, xd, yd, zd) = geocentric b ((jd -. 2451545.0) /. 36525.0) e in
  finish fr jd dist x y z xd yd zd ~speed ~nutation

(** Apparent geocentric Sun: −Earth (heliocentric origin), with aberration. *)
let sun_apparent fr jd (e : float array) ~speed ~nutation =
  let dist = Float.sqrt ((e.(0) *. e.(0)) +. (e.(1) *. e.(1)) +. (e.(2) *. e.(2))) in
  let k = dist /. c_au_day in
  let ae i = -.gm_sun *. e.(i) /. (dist *. dist *. dist) in
  finish fr jd dist (-.e.(0) +. (k *. e.(3))) (-.e.(1) +. (k *. e.(4))) (-.e.(2) +. (k *. e.(5)))
    (-.e.(3) +. (k *. ae 0)) (-.e.(4) +. (k *. ae 1)) (-.e.(5) +. (k *. ae 2)) ~speed ~nutation

type body =
  | Sun | Mercury | Venus | Mars | Jupiter | Saturn | Uranus | Neptune | Pluto
  | Chiron | Ceres | Pallas | Juno | Vesta

let data = function
  | Mercury -> Ephemeris_data.mercury | Venus -> Ephemeris_data.venus | Mars -> Ephemeris_data.mars
  | Jupiter -> Ephemeris_data.jupiter | Saturn -> Ephemeris_data.saturn | Uranus -> Ephemeris_data.uranus
  | Neptune -> Ephemeris_data.neptune | Pluto -> Ephemeris_data.pluto | Chiron -> Ephemeris_data.chiron
  | Ceres -> Ephemeris_data.ceres | Pallas -> Ephemeris_data.pallas | Juno -> Ephemeris_data.juno
  | Vesta -> Ephemeris_data.vesta | Sun -> Ephemeris_data.earth

let domain = function
  | Chiron -> Ephemeris_data.chiron_domain | Ceres -> Ephemeris_data.ceres_domain
  | Pallas -> Ephemeris_data.pallas_domain | Juno -> Ephemeris_data.juno_domain
  | Vesta -> Ephemeris_data.vesta_domain | _ -> Ephemeris_data.earth_domain

let nan_position = { longitude = Float.nan; latitude = Float.nan; distance = Float.nan; longitude_speed = Float.nan; is_retrograde = false }

(** Position of a body at a TT Julian Date (NaN fields outside the body's domain). *)
let position ?(speed = true) ?(nutation = false) b jd =
  if not (in_domain (domain b) jd) then nan_position
  else begin
    let e = Array.make 6 0.0 in
    let t = (jd -. 2451545.0) /. 36525.0 in
    let fr = date_frame t in
    earth_state t e;
    match b with
    | Sun -> sun_apparent fr jd e ~speed ~nutation
    | _ -> apparent fr (data b) jd e ~speed ~nutation
  end

(** Several bodies at one date, sharing Earth's state. *)
let positions ?(speed = true) ?(nutation = false) (bs : body array) jd =
  let e = Array.make 6 0.0 in
  let t = (jd -. 2451545.0) /. 36525.0 in
  let fr = date_frame t in
  earth_state t e;
  Array.map (fun b ->
    if not (in_domain (domain b) jd) then nan_position
    else match b with Sun -> sun_apparent fr jd e ~speed ~nutation | _ -> apparent fr (data b) jd e ~speed ~nutation) bs

(* JS-facing entry points (plain positional arguments; bodies by index in [bodies]) *)
let bodies = [| Sun; Mercury; Venus; Mars; Jupiter; Saturn; Uranus; Neptune; Pluto; Chiron; Ceres; Pallas; Juno; Vesta |]
let body_names = [| "Sun"; "Mercury"; "Venus"; "Mars"; "Jupiter"; "Saturn"; "Uranus"; "Neptune"; "Pluto"; "Chiron"; "Ceres"; "Pallas"; "Juno"; "Vesta" |]
let position_at (i : int) jd speed nutation = position ~speed ~nutation (Array.unsafe_get bodies i) jd
let positions_at (is : int array) jd speed nutation = positions ~speed ~nutation (Array.map (fun i -> Array.unsafe_get bodies i) is) jd
