(* Evaluation of the derived heliocentric ephemeris in the mean ecliptic and equinox of date.
   Spec: formal/Spec/Ephemeris.lean (Spec.Ephemeris), formal/Spec/Orbit.lean (Spec.Orbit).
     position = |K| e^ρ (cos β (cos λ u + sin λ v) + sin β w)      ([Spec.Ephemeris.curvilinear])
   K: Kepler state of the mean equinoctial elements; u, v, w: radial, along-track, normal of K;
   ρ, λ, β: polynomial + Σ P_c(T) cos θ + P_s(T) sin θ with θ an integer combination of the
   argument polynomials. One fast sincos per argument; multiples by rotation
   ([Spec.Numerics.sinCosMul]); every term by complex products ([Spec.Frames.combination]).
   Velocity is the analytic time derivative of the same expression. *)

open Ephemeris_types

let day_per_century = 36525.0

(* value and T-derivative of a polynomial in T *)
let[@inline] poly_dpoly (c : float array) t (out : float array) =
  let n = Array.length c in
  let v = ref 0.0 and d = ref 0.0 in
  for i = n - 1 downto 0 do
    d := !d *. t +. !v;
    v := !v *. t +. Array.unsafe_get c i
  done;
  Array.unsafe_set out 0 !v;
  Array.unsafe_set out 1 !d

(** Block offsets of an argument table: argument a occupies [off.(a), off.(a + 1)): its rate θ̇,
    then the multiples e^{i j θ} for j = 0..kmax.(a) as (cos, sin) pairs. *)
let offsets (kmax : int array) =
  let n = Array.length kmax in
  let off = Array.make (n + 1) 0 in
  for a = 0 to n - 1 do
    Array.unsafe_set off (a + 1) (Array.unsafe_get off a + (2 * (Array.unsafe_get kmax a + 1)) + 1)
  done;
  off

(** Argument table at T in one array, laid out by [offsets]. One fast sincos per argument,
    multiples by rotation ([Spec.Numerics.sinCosMul]). *)
let arg_table (args : float array array) (kmax : int array) (off : int array) t =
  let na = Array.length args in
  (* create_float: every slot a term reads is written below (multiples j ≥ 1 and the rate); in JS
     it is a float-only allocation site, unlike Array.make, whose element kind V8 learns from every
     caller (records elsewhere would make this table box its doubles) *)
  let e = Array.create_float (Array.unsafe_get off na) in
  for a = 0 to na - 1 do
    let km = Array.unsafe_get kmax a in
    if km > 0 then begin
      let c = Array.unsafe_get args a in
      let v = ref 0.0 and d = ref 0.0 in
      for i = Array.length c - 1 downto 0 do
        d := (!d *. t) +. !v;
        v := (!v *. t) +. Array.unsafe_get c i
      done;
      let r = Array.unsafe_get off a in
      Array.unsafe_set e r (!d /. day_per_century);
      let o = r + 1 in
      Array.unsafe_set e o 1.0;
      Numerics.sin_cos_into !v e (o + 2);
      (* sin_cos_into writes (sin, cos); store as (cos, sin) pairs *)
      let s1 = Array.unsafe_get e (o + 2) and c1 = Array.unsafe_get e (o + 3) in
      Array.unsafe_set e (o + 2) c1;
      Array.unsafe_set e (o + 3) s1;
      for j = 2 to km do
        let pc = Array.unsafe_get e (o + (2 * j) - 2) and ps = Array.unsafe_get e (o + (2 * j) - 1) in
        Array.unsafe_set e (o + (2 * j)) ((pc *. c1) -. (ps *. s1));
        Array.unsafe_set e (o + (2 * j) + 1) ((ps *. c1) +. (pc *. s1))
      done
    end
  done;
  e

(** Values and T-derivatives (per day) of up to three series components sharing argument
    polynomials [args] (rad, highest multiple [kmax]) and a term list ([Ephemeris_types] layout) at
    T, into [cv], [cd]. One fast sincos per argument; multiples by rotation
    ([Spec.Numerics.sinCosMul]); each distinct argument combination by complex products
    ([Spec.Frames.combination]) once for all components using it. Bodies (ρ, ℓ, β) and the
    nutation (Δψ, Δε) share it. *)
let components (args : float array array) (kmax : int array) (comps : comp array) (tm : int array) (cf : int array) t
    (cv : float array) (cd : float array) =
  let off = offsets kmax in
  let e = arg_table args kmax off t in
  let u = t /. 10.0 in
  let nc = Array.length comps in
  (* per component: value, u-derivative and θ̇ sums, in units of its q *)
  let acc = [| 0.0; 0.0; 0.0; 0.0; 0.0; 0.0; 0.0; 0.0; 0.0 |] in
  let len = Array.length tm in
  let p = ref 0 and q = ref 0 in
  while !p < len do
    let hdr = Array.unsafe_get tm !p in
    let cnt = hdr land 15 in
    (* z = Π e^{i m_a θ_a}, θ̇ = Σ m_a θ̇_a *)
    let zr = ref 1.0 and zi = ref 0.0 and th = ref 0.0 in
    for x = !p + 1 to !p + cnt do
      let ent = Array.unsafe_get tm x in
      let a = ent lsr 6 and m = (ent land 63) - 32 in
      let r = Array.unsafe_get off a in
      let o = r + 1 + (2 * abs m) in
      let er = Array.unsafe_get e o and ei = if m > 0 then Array.unsafe_get e (o + 1) else -.Array.unsafe_get e (o + 1) in
      let nr = (!zr *. er) -. (!zi *. ei) in
      zi := (!zr *. ei) +. (!zi *. er);
      zr := nr;
      th := !th +. (float_of_int m *. Array.unsafe_get e r)
    done;
    p := !p + cnt + 1;
    for ci = 0 to nc - 1 do
      let ox = (hdr lsr (4 + (3 * ci))) land 7 in
      if ox > 0 then begin
        (* P_c, P_s in u and their u-derivatives *)
        let pc = ref 0.0 and ps = ref 0.0 and dpc = ref 0.0 and dps = ref 0.0 in
        let q0 = !q in
        for o = ox - 1 downto 0 do
          let cc = float_of_int (Array.unsafe_get cf (q0 + (2 * o))) and cs = float_of_int (Array.unsafe_get cf (q0 + (2 * o) + 1)) in
          dpc := (!dpc *. u) +. !pc; pc := (!pc *. u) +. cc;
          dps := (!dps *. u) +. !ps; ps := (!ps *. u) +. cs
        done;
        q := q0 + (2 * ox);
        let k = 3 * ci in
        Array.unsafe_set acc k (Array.unsafe_get acc k +. ((!pc *. !zr) +. (!ps *. !zi)));
        Array.unsafe_set acc (k + 1) (Array.unsafe_get acc (k + 1) +. ((!dpc *. !zr) +. (!dps *. !zi)));
        Array.unsafe_set acc (k + 2) (Array.unsafe_get acc (k + 2) +. (!th *. ((!ps *. !zr) -. (!pc *. !zi))))
      end
    done
  done;
  let pd = [| 0.0; 0.0 |] in
  for ci = 0 to nc - 1 do
    let c = Array.unsafe_get comps ci in
    poly_dpoly c.poly t pd;
    let k = 3 * ci in
    Array.unsafe_set cv ci (Array.unsafe_get pd 0 +. (c.q *. Array.unsafe_get acc k));
    Array.unsafe_set cd ci
      ((Array.unsafe_get pd 1 /. day_per_century)
      +. (c.q *. ((Array.unsafe_get acc (k + 1) /. (10.0 *. day_per_century)) +. Array.unsafe_get acc (k + 2))))
  done

(** Heliocentric position (AU) and velocity (AU/day) of [b] at T (TDB centuries) into [out.(0..5)]. *)
let state (b : body) t (out : float array) =
  let pd = [| 0.0; 0.0 |] in
  (* mean elements and their rates *)
  let el = [| 0.0; 0.0; 0.0; 0.0; 0.0; 0.0 |] and eld = [| 0.0; 0.0; 0.0; 0.0; 0.0; 0.0 |] in
  for i = 0 to 5 do
    poly_dpoly (Array.unsafe_get b.el i) t pd;
    Array.unsafe_set el i (Array.unsafe_get pd 0);
    Array.unsafe_set eld i (Array.unsafe_get pd 1 /. day_per_century)
  done;
  let k = [| 0.0; 0.0; 0.0; 0.0; 0.0; 0.0 |] in
  Celestine_core.Orbit.state b.mu el.(0) el.(1) el.(2) el.(3) el.(4) el.(5) 4 k;
  (* Kepler velocity: n ∂K/∂λ scaled to the actual λ̇ (long-period terms included) *)
  let n = Float.sqrt (b.mu /. (el.(0) *. el.(0) *. el.(0))) in
  let scale = eld.(5) /. n in
  for i = 3 to 5 do Array.unsafe_set k i (Array.unsafe_get k i *. scale) done;
  (* the slow elements a, h, k, p, q drift too (most at the span's ends): their part of K̇ as a
     one-day forward difference at fixed λ *)
  let k2 = [| 0.0; 0.0; 0.0; 0.0; 0.0; 0.0 |] in
  Celestine_core.Orbit.state b.mu (el.(0) +. eld.(0)) (el.(1) +. eld.(1)) (el.(2) +. eld.(2)) (el.(3) +. eld.(3))
    (el.(4) +. eld.(4)) el.(5) 4 k2;
  for i = 0 to 2 do Array.unsafe_set k (i + 3) (Array.unsafe_get k (i + 3) +. Array.unsafe_get k2 i -. Array.unsafe_get k i) done;
  let cv = [| 0.0; 0.0; 0.0 |] and cd = [| 0.0; 0.0; 0.0 |] in
  components b.args b.kmax b.comps b.terms b.coef t cv cd;
  (* local frame of K and its rotation *)
  let kx = k.(0) and ky = k.(1) and kz = k.(2) and vx = k.(3) and vy = k.(4) and vz = k.(5) in
  let r = Float.sqrt ((kx *. kx) +. (ky *. ky) +. (kz *. kz)) in
  let ux = kx /. r and uy = ky /. r and uz = kz /. r in
  let hx = (ky *. vz) -. (kz *. vy) and hy = (kz *. vx) -. (kx *. vz) and hz = (kx *. vy) -. (ky *. vx) in
  let hn = Float.sqrt ((hx *. hx) +. (hy *. hy) +. (hz *. hz)) in
  let wx = hx /. hn and wy = hy /. hn and wz = hz /. hn in
  let vvx = (wy *. uz) -. (wz *. uy) and vvy = (wz *. ux) -. (wx *. uz) and vvz = (wx *. uy) -. (wy *. ux) in
  let rdot = ((ux *. vx) +. (uy *. vy) +. (uz *. vz)) in
  let om = hn /. (r *. r) in
  (* curvilinear residual *)
  let rho = cv.(0) and lam = cv.(1) and bet = cv.(2) in
  let sc = [| 0.0; 0.0; 0.0; 0.0 |] in
  Numerics.sin_cos_into lam sc 0;
  Numerics.sin_cos_into bet sc 2;
  let sl = sc.(0) and cl = sc.(1) and sb = sc.(2) and cb = sc.(3) in
  let g = r *. Float.exp rho in
  (* direction in (u, v, w) *)
  let a1 = cb *. cl and a2 = cb *. sl and a3 = sb in
  out.(0) <- g *. ((a1 *. ux) +. (a2 *. vvx) +. (a3 *. wx));
  out.(1) <- g *. ((a1 *. uy) +. (a2 *. vvy) +. (a3 *. wy));
  out.(2) <- g *. ((a1 *. uz) +. (a2 *. vvz) +. (a3 *. wz));
  (* derivative: ġ/g = ṙ/r + ρ̇; u̇ = ω v, v̇ = −ω u (w nearly fixed); direction rates from λ̇, β̇ *)
  let gd = g *. ((rdot /. r) +. cd.(0)) in
  let ld = cd.(1) +. om and bd = cd.(2) in
  let d1 = (-.sb *. bd *. cl) -. (cb *. sl *. ld) and d2 = (-.sb *. bd *. sl) +. (cb *. cl *. ld) and d3 = cb *. bd in
  (* d/dt (a1 u + a2 v + a3 w) with u̇ = ω v, v̇ = −ω u already folded into λ̇ + ω *)
  out.(3) <- (gd *. ((a1 *. ux) +. (a2 *. vvx) +. (a3 *. wx))) +. (g *. ((d1 *. ux) +. (d2 *. vvx) +. (d3 *. wx)));
  out.(4) <- (gd *. ((a1 *. uy) +. (a2 *. vvy) +. (a3 *. wy))) +. (g *. ((d1 *. uy) +. (d2 *. vvy) +. (d3 *. wy)));
  out.(5) <- (gd *. ((a1 *. uz) +. (a2 *. vvz) +. (a3 *. wz))) +. (g *. ((d1 *. uz) +. (d2 *. vvz) +. (d3 *. wz)))

(** A planar vector series at T: x, y and their rates (per day) into [out.(0..3)]. Each term's
    argument product is formed once for both components. *)
let vector2 (v : vec2) t (out : float array) =
  let off = offsets v.v_kmax in
  let e = arg_table v.v_args v.v_kmax off t in
  let u = t /. 10.0 in
  let sx = ref 0.0 and sy = ref 0.0 and dux = ref 0.0 and duy = ref 0.0 and tx = ref 0.0 and ty = ref 0.0 in
  let tm = v.v_terms and cx = v.v_cx and cy = v.v_cy in
  let len = Array.length tm in
  let p = ref 0 and q = ref 0 in
  while !p < len do
    let hdr = Array.unsafe_get tm !p in
    let ord = hdr land 7 and cnt = hdr lsr 3 in
    let zr = ref 1.0 and zi = ref 0.0 and th = ref 0.0 in
    for x = !p + 1 to !p + cnt do
      let ent = Array.unsafe_get tm x in
      let a = ent lsr 6 and m = (ent land 63) - 32 in
      let r = Array.unsafe_get off a in
      let o = r + 1 + (2 * abs m) in
      let er = Array.unsafe_get e o and ei = if m > 0 then Array.unsafe_get e (o + 1) else -.Array.unsafe_get e (o + 1) in
      let nr = (!zr *. er) -. (!zi *. ei) in
      zi := (!zr *. ei) +. (!zi *. er);
      zr := nr;
      th := !th +. (float_of_int m *. Array.unsafe_get e r)
    done;
    p := !p + cnt + 1;
    let q0 = !q in
    let ac = ref 0.0 and as_ = ref 0.0 and dac = ref 0.0 and das = ref 0.0 in
    let bc = ref 0.0 and bs = ref 0.0 and dbc = ref 0.0 and dbs = ref 0.0 in
    for o = ord downto 0 do
      let i = q0 + (2 * o) in
      dac := (!dac *. u) +. !ac; ac := (!ac *. u) +. float_of_int (Array.unsafe_get cx i);
      das := (!das *. u) +. !as_; as_ := (!as_ *. u) +. float_of_int (Array.unsafe_get cx (i + 1));
      dbc := (!dbc *. u) +. !bc; bc := (!bc *. u) +. float_of_int (Array.unsafe_get cy i);
      dbs := (!dbs *. u) +. !bs; bs := (!bs *. u) +. float_of_int (Array.unsafe_get cy (i + 1))
    done;
    q := q0 + (2 * (ord + 1));
    sx := !sx +. ((!ac *. !zr) +. (!as_ *. !zi));
    sy := !sy +. ((!bc *. !zr) +. (!bs *. !zi));
    dux := !dux +. ((!dac *. !zr) +. (!das *. !zi));
    duy := !duy +. ((!dbc *. !zr) +. (!dbs *. !zi));
    tx := !tx +. (!th *. ((!as_ *. !zr) -. (!ac *. !zi)));
    ty := !ty +. (!th *. ((!bs *. !zr) -. (!bc *. !zi)))
  done;
  let qv = v.v_q in
  let px = v.v_px and py = v.v_py in
  let vx = ref 0.0 and dx = ref 0.0 and vy = ref 0.0 and dy = ref 0.0 in
  for i = Array.length px - 1 downto 0 do dx := (!dx *. t) +. !vx; vx := (!vx *. t) +. Array.unsafe_get px i done;
  for i = Array.length py - 1 downto 0 do dy := (!dy *. t) +. !vy; vy := (!vy *. t) +. Array.unsafe_get py i done;
  Array.unsafe_set out 0 (!vx +. (qv *. !sx));
  Array.unsafe_set out 1 (!vy +. (qv *. !sy));
  Array.unsafe_set out 2 ((!dx /. day_per_century) +. (qv *. ((!dux /. (10.0 *. day_per_century)) +. !tx)));
  Array.unsafe_set out 3 ((!dy /. day_per_century) +. (qv *. ((!duy /. (10.0 *. day_per_century)) +. !ty)))
