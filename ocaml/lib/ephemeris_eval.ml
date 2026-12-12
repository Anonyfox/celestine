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

(** Heliocentric position (AU) and velocity (AU/day) of [b] at T (TDB centuries) into [out.(0..5)]. *)
let state (b : body) t (out : float array) =
  let pd = Array.make 2 0.0 in
  (* mean elements and their rates *)
  let el = Array.make 6 0.0 and eld = Array.make 6 0.0 in
  for i = 0 to 5 do
    poly_dpoly (Array.unsafe_get b.el i) t pd;
    Array.unsafe_set el i (Array.unsafe_get pd 0);
    Array.unsafe_set eld i (Array.unsafe_get pd 1 /. day_per_century)
  done;
  let k = Array.make 6 0.0 in
  Celestine_core.Orbit.state b.mu el.(0) el.(1) el.(2) el.(3) el.(4) el.(5) 4 k;
  (* Kepler velocity is n ∂K/∂λ; the mean longitude actually advances at λ̇ (frame precession and
     long-period terms included), the other elements' rates are below 1e-6 of it *)
  let n = Float.sqrt (b.mu /. (el.(0) *. el.(0) *. el.(0))) in
  let scale = eld.(5) /. n in
  for i = 3 to 5 do Array.unsafe_set k i (Array.unsafe_get k i *. scale) done;
  (* arguments: e^{i j θ} for j = 0..kmax, and θ̇ *)
  let na = Array.length b.args in
  let km = b.kmax in
  let stride = 2 * (km + 1) in
  let e = Array.make (na * stride) 0.0 in
  let rate = Array.make na 0.0 in
  for a = 0 to na - 1 do
    poly_dpoly (Array.unsafe_get b.args a) t pd;
    Array.unsafe_set rate a (Array.unsafe_get pd 1 /. day_per_century);
    let o = a * stride in
    Array.unsafe_set e o 1.0;
    Array.unsafe_set e (o + 1) 0.0;
    Numerics.sin_cos_into (Array.unsafe_get pd 0) e (o + 2);
    (* sin_cos_into writes (sin, cos); store as (cos, sin) pairs *)
    let s1 = Array.unsafe_get e (o + 2) and c1 = Array.unsafe_get e (o + 3) in
    Array.unsafe_set e (o + 2) c1;
    Array.unsafe_set e (o + 3) s1;
    for j = 2 to km do
      let pc = Array.unsafe_get e (o + (2 * j) - 2) and ps = Array.unsafe_get e (o + (2 * j) - 1) in
      Array.unsafe_set e (o + (2 * j)) ((pc *. c1) -. (ps *. s1));
      Array.unsafe_set e (o + (2 * j) + 1) ((ps *. c1) +. (pc *. s1))
    done
  done;
  (* components ρ, λ, β and their time derivatives *)
  let cv = Array.make 3 0.0 and cd = Array.make 3 0.0 in
  for ci = 0 to 2 do
    let c = Array.unsafe_get b.comps ci in
    poly_dpoly c.poly t pd;
    let v = ref (Array.unsafe_get pd 0) and d = ref (Array.unsafe_get pd 1 /. day_per_century) in
    let nt = Array.length c.order in
    let q = ref 0 in
    for term = 0 to nt - 1 do
      (* z = Π e^{i k_a θ_a} *)
      let zr = ref 1.0 and zi = ref 0.0 and th = ref 0.0 in
      let base = term * na in
      for a = 0 to na - 1 do
        let m = Array.unsafe_get c.mult (base + a) in
        if m <> 0 then begin
          let o = (a * stride) + (2 * abs m) in
          let er = Array.unsafe_get e o and ei = if m > 0 then Array.unsafe_get e (o + 1) else -.Array.unsafe_get e (o + 1) in
          let nr = (!zr *. er) -. (!zi *. ei) in
          zi := (!zr *. ei) +. (!zi *. er);
          zr := nr;
          th := !th +. (float_of_int m *. Array.unsafe_get rate a)
        end
      done;
      (* P_c, P_s and their T-derivatives *)
      let ord = Array.unsafe_get c.order term in
      let pc = ref 0.0 and ps = ref 0.0 and dpc = ref 0.0 and dps = ref 0.0 in
      for o = ord downto 0 do
        let cc = Array.unsafe_get c.coef (!q + (2 * o)) and cs = Array.unsafe_get c.coef (!q + (2 * o) + 1) in
        dpc := !dpc *. t +. !pc; pc := !pc *. t +. cc;
        dps := !dps *. t +. !ps; ps := !ps *. t +. cs
      done;
      q := !q + (2 * (ord + 1));
      v := !v +. (!pc *. !zr) +. (!ps *. !zi);
      d := !d +. (((!dpc *. !zr) +. (!dps *. !zi)) /. day_per_century) +. (!th *. ((!ps *. !zr) -. (!pc *. !zi)))
    done;
    Array.unsafe_set cv ci !v;
    Array.unsafe_set cd ci !d
  done;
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
  let sc = Array.make 4 0.0 in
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
