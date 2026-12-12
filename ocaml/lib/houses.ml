(* Houses: angles and the seven house systems. Spec: formal/Spec/Houses.lean (Spec.Houses).

   Pure spherical geometry in degrees. The frame of one call is (sin θ, cos θ) of the sidereal
   angle of the meridian (RAMC = local sidereal time), sin ε and cos ε of the obliquity, and
   tan φ (or sin φ, cos φ) of the latitude. Every angle and quadrant cusp is then one atan2
   (Spec.Houses.dot_ecl_lon); offsets of 30° are angle additions with literal constants.
   Placidus solves its semi-arc equation by safeguarded Newton with no transcendental call per
   step (Spec.Houses.sin_two_arctan, cos_two_arctan).

   Transcendental calls per query (atan2 counted): midheaven 4, ascendant 5, angles 6;
   regiomontanus 8, campanus 9, koch 11, placidus 8 (+ arithmetic Newton steps, mean 3.8). *)

let deg_to_rad = Numerics.deg_to_rad
let rad_to_deg = Numerics.rad_to_deg
let sqrt3 = 1.7320508075688772 (* fl(√3) *)

(* Spec.Numerics.normDeg_of_rem with k = 0 on an atan2 result in (−180, 180]: one addition,
   which can round only onto 360 itself. *)
let wrap_half d =
  if d < 0.0 then
    let s = d +. 360.0 in
    if s >= 360.0 then 0.0 else s
  else d

(** Spec.Houses.lon in degrees, reduced to [0, 360). *)
let lon y x = wrap_half (Float.atan2 y x *. rad_to_deg)

(** Spec.Numerics.normDeg (x + 180) for x in [0, 360): x − 180 is exact (Sterbenz). *)
let opposite x =
  if x < 180.0 then
    let s = x +. 180.0 in
    if s >= 360.0 then 0.0 else s
  else x -. 180.0

(* cos from sin for angles in [−90°, 90°]: (1 − s)(1 + s) keeps relative accuracy (1 − s is exact
   for s ≥ 1/2, Sterbenz). Spec: cos x = √(1 − sin² x) for cos x ≥ 0. *)
let[@inline] cos_of_sin s = Float.sqrt ((1.0 -. s) *. (1.0 +. s))

type angles = { ascendant : float; midheaven : float; descendant : float; imumCoeli : float }
type cusps = { cusps : float array }

(* ---- angles from the sidereal angle (Spec.Houses.mc, asc) ---- *)

(** [Spec.Houses.mc]: MC of local sidereal time [lst] (degrees). *)
let midheaven lst obliquity =
  let t = lst *. deg_to_rad in
  let se = Float.sin (obliquity *. deg_to_rad) in
  lon (Float.sin t) (cos_of_sin se *. Float.cos t)

(** [Spec.Houses.asc]: the formula's intersection of ecliptic and horizon. Outside the polar
    circles it is the rising point ([Spec.Houses.asc_spec]); inside them its side is the sign of
    [Spec.Houses.k] ([asc_east]): the western point when k < 0, as main and ERFA's
    [pole × zenith]. *)
let ascendant lst obliquity latitude =
  let t = lst *. deg_to_rad in
  let se = Float.sin (obliquity *. deg_to_rad) in
  let tf = Float.tan (latitude *. deg_to_rad) in
  lon (Float.cos t) (-.((Float.sin t *. cos_of_sin se) +. (tf *. se)))

let angles lst obliquity latitude =
  let t = lst *. deg_to_rad in
  let se = Float.sin (obliquity *. deg_to_rad) in
  let ce = cos_of_sin se in
  let tf = Float.tan (latitude *. deg_to_rad) in
  let st = Float.sin t and ct = Float.cos t in
  let a = lon ct (-.((st *. ce) +. (tf *. se))) in
  let m = lon st (ce *. ct) in
  { ascendant = a; midheaven = m; descendant = opposite a; imumCoeli = opposite m }

(* ---- closed forms on the angles ---- *)

(** [Spec.Houses.equal]. *)
let equal ascendant =
  let a = Numerics.norm_deg ascendant in
  let c i =
    let x = a +. (30.0 *. i) in
    if x >= 360.0 then x -. 360.0 else x
  in
  { cusps = [| a; c 1.0; c 2.0; c 3.0; c 4.0; c 5.0; c 6.0; c 7.0; c 8.0; c 9.0; c 10.0; c 11.0 |] }

(** [Spec.Houses.wholeSign] (integer multiples of 30 are exact). *)
let whole_sign ascendant =
  let h = 30.0 *. Float.floor (Numerics.norm_deg ascendant /. 30.0) in
  let c i =
    let x = h +. (30.0 *. i) in
    if x >= 360.0 then x -. 360.0 else x
  in
  { cusps = [| h; c 1.0; c 2.0; c 3.0; c 4.0; c 5.0; c 6.0; c 7.0; c 8.0; c 9.0; c 10.0; c 11.0 |] }

(** [Spec.Houses.sep]: main's signed separation in (−180, 180] of normalised angles. *)
let[@inline] sep a b =
  let d = b -. a in
  if d > 180.0 then d -. 360.0 else if d <= -180.0 then d +. 360.0 else d

let porphyry_cusps a m =
  let d = opposite a and i = opposite m in
  let q1 = sep a i and q2 = sep i d and q3 = sep d m and q4 = sep m a in
  let n = Numerics.norm_deg in
  [|
    a;
    n (a +. (q1 /. 3.0));
    n (a +. (q1 *. 2.0 /. 3.0));
    i;
    n (i +. (q2 /. 3.0));
    n (i +. (q2 *. 2.0 /. 3.0));
    d;
    n (d +. (q3 /. 3.0));
    n (d +. (q3 *. 2.0 /. 3.0));
    m;
    n (m +. (q4 /. 3.0));
    n (m +. (q4 *. 2.0 /. 3.0));
  |]

(** [Spec.Houses.porphyry]. *)
let porphyry ascendant midheaven =
  { cusps = porphyry_cusps (Numerics.norm_deg ascendant) (Numerics.norm_deg midheaven) }

(* ---- quadrant systems from (ASC, MC, φ, ε): main's signature ---- *)

(* The quadrant ring from ASC, MC and cusps 11, 12, 2, 3. *)
let ring a m c11 c12 c2 c3 =
  [| a; c2; c3; opposite m; opposite c11; opposite c12; opposite a; opposite c2; opposite c3; m; c11; c12 |]

(* Regiomontanus and Campanus share [Spec.Houses.houseCusp] with u = ±√3, ±1 (sin a scaled by 2
   for a = ±60°, ±30°) and (v, w) = (v1, w1) for |a| = 60°, (v2, w2) for |a| = 30°. *)
let projected a m st ct se ce v1 w1 v2 w2 =
  let x = sqrt3 *. st and y = sqrt3 *. ct in
  let c11 = lon (x +. (ct *. v1)) ((ce *. (y -. (st *. v1))) -. (se *. w1)) in
  let c12 = lon (st +. (ct *. v2)) ((ce *. (ct -. (st *. v2))) -. (se *. w2)) in
  let c2 = lon (ct *. v2 -. st) ((ce *. (-.ct -. (st *. v2))) -. (se *. w2)) in
  let c3 = lon (ct *. v1 -. x) ((ce *. (-.y -. (st *. v1))) -. (se *. w1)) in
  { cusps = ring a m c11 c12 c2 c3 }

(* (sin θ, cos θ) of the RAMC from a given MC: Spec.Houses.mc_ra, (cos θ, sin θ) ∝
   (cos MC, cos ε sin MC). The callers inline this normalisation. *)

(** [Spec.Houses.regio] for cusps 11, 12, 2, 3 (a = 60°, 30°, −30°, −60°): (u, v, w) = (sin a,
    cos a, tan φ cos a), main's pole heights. *)
let regiomontanus ascendant midheaven latitude obliquity =
  let a = Numerics.norm_deg ascendant and m = Numerics.norm_deg midheaven in
  let se = Float.sin (obliquity *. deg_to_rad) in
  let ce = cos_of_sin se in
  let mr = m *. deg_to_rad in
  let sm = Float.sin mr *. ce and cm = Float.cos mr in
  let r = 1.0 /. Float.sqrt ((cm *. cm) +. (sm *. sm)) in
  let tf = Float.tan (latitude *. deg_to_rad) in
  projected a m (sm *. r) (cm *. r) se ce 1.0 tf sqrt3 (sqrt3 *. tf)

(** [Spec.Houses.campanus]: (u, v, w) = (sin a, cos a cos φ, cos a sin φ). *)
let campanus ascendant midheaven latitude obliquity =
  let a = Numerics.norm_deg ascendant and m = Numerics.norm_deg midheaven in
  let se = Float.sin (obliquity *. deg_to_rad) in
  let ce = cos_of_sin se in
  let mr = m *. deg_to_rad in
  let sm = Float.sin mr *. ce and cm = Float.cos mr in
  let r = 1.0 /. Float.sqrt ((cm *. cm) +. (sm *. sm)) in
  let f = latitude *. deg_to_rad in
  let sf = Float.sin f and cf = Float.cos f in
  projected a m (sm *. r) (cm *. r) se ce cf sf (sqrt3 *. cf) (sqrt3 *. sf)

(* Within a polar circle (|φ| ≥ 90° − ε, where |tan φ tan ε| ≥ 1: Spec.Houses.nonpolar_q gives
   the converse) Placidus and Koch are undefined; like main, return Porphyry. *)
let[@inline] polar latitude obliquity = Float.abs latitude >= 90.0 -. obliquity

(* sin, cos of 30° and 60° *)
let half = 0.5
let h3 = 0.8660254037844386 (* fl(√3/2) *)

(* ASC (Spec.Houses.asc) at θ + β from sin θ, cos θ, sin β = s, cos β = c; k = tan φ sin ε. *)
let asc_rotated st ct ce k s c =
  let sn = (st *. c) +. (ct *. s) and cs = (ct *. c) -. (st *. s) in
  lon cs (-.((sn *. ce) +. k))

(** [Spec.Houses.koch] via [koch_runtime]: cusp j = ASC at θ + j (30° + D), D = asin(q sin θ)/3. *)
let koch ascendant midheaven latitude obliquity =
  let a = Numerics.norm_deg ascendant and m = Numerics.norm_deg midheaven in
  if polar latitude obliquity then { cusps = porphyry_cusps a m }
  else begin
    let se = Float.sin (obliquity *. deg_to_rad) in
    let ce = cos_of_sin se in
    let mr = m *. deg_to_rad in
    let sm = Float.sin mr *. ce and cm = Float.cos mr in
    let r = 1.0 /. Float.sqrt ((cm *. cm) +. (sm *. sm)) in
    let st = sm *. r and ct = cm *. r in
    let tf = Float.tan (latitude *. deg_to_rad) in
    let d = Float.asin (tf *. se /. ce *. st) /. 3.0 in
    let sd = Float.sin d and cd = Float.cos d in
    (* β1 = 30° + D, β2 = 60° + 2D *)
    let s1 = (half *. cd) +. (h3 *. sd) and c1 = (h3 *. cd) -. (half *. sd) in
    let s2 = 2.0 *. s1 *. c1 and c2 = (c1 -. s1) *. (c1 +. s1) in
    let k = tf *. se in
    {
      cusps =
        ring a m
          (asc_rotated st ct ce k (-.s2) c2)
          (asc_rotated st ct ce k (-.s1) c1)
          (asc_rotated st ct ce k s1 c1)
          (asc_rotated st ct ce k s2 c2);
    }
  end

(* tan 15°: the bracket |u| ≤ π/6 in t = tan(u/2) (Spec.Houses.bracket_t) *)
let t15 = 0.2679491924311227

(** One Placidus cusp, solved for t = tan(u/2): right ascension α = b + m u with sin 3u = q sin(b + m u), |u| ≤ π/6
    ([Spec.Houses.placidus_u_iff]; unique by [placidus_exists_unique], bracketed by
    [placidus_bracket]), then its longitude ([Spec.Houses.placidusLon]). Newton in t = tan(u/2)
    while it stays inside the bracket and for at most 8 steps, bisection after that: at most
    8 + 54 steps, the last 54 halving a bracket of width 2 tan 15° below 6e-17. *)
let placidus_solve sb cb two q steps =
  let lo = ref (-.t15) and hi = ref t15 and t = ref 0.0 and i = ref 0 and fin = ref false in
  while not !fin do
    let tv = !t in
    let tt = tv *. tv in
    let d = 1.0 /. (1.0 +. tt) in
    let s = 2.0 *. tv *. d and c = (1.0 -. tt) *. d in
    let ss = s *. s in
    let sm = if two then 2.0 *. s *. c else s and cm = if two then 1.0 -. (2.0 *. ss) else c in
    let f = (s *. (3.0 -. (4.0 *. ss))) -. (q *. ((sb *. cm) +. (cb *. sm))) in
    if f < 0.0 then lo := tv else hi := tv;
    let n = !i in
    i := n + 1;
    if f = 0.0 || n >= 62 then fin := true
    else begin
      let cos_a = (cb *. cm) -. (sb *. sm) in
      let df =
        ((3.0 *. c *. (1.0 -. (4.0 *. ss))) -. ((if two then 2.0 else 1.0) *. q *. cos_a)) *. 2.0 *. d
      in
      let nt = tv -. (f /. df) in
      if n < 8 && nt >= !lo && nt <= !hi then begin
        t := nt;
        if Float.abs (nt -. tv) <= 1e-11 then fin := true
      end
      else t := (!lo +. !hi) *. 0.5
    end
  done;
  (* [steps]: the number of residual evaluations instead (tests only) *)
  if steps then float !i else !t

let placidus_cusp sb cb two q ce =
  let tv = placidus_solve sb cb two q false in
  let tt = tv *. tv in
  let d = 1.0 /. (1.0 +. tt) in
  let s = 2.0 *. tv *. d and c = (1.0 -. tt) *. d in
  let sm = if two then 2.0 *. s *. c else s and cm = if two then 1.0 -. (2.0 *. s *. s) else c in
  lon ((sb *. cm) +. (cb *. sm)) (ce *. ((cb *. cm) -. (sb *. sm)))

(** [Spec.Houses.placidusMap] cusps 11, 12, 2, 3: b = θ + 30°, 60°, 120°, 150°, m = 1, 2, 2, 1. *)
let placidus ascendant midheaven latitude obliquity =
  let a = Numerics.norm_deg ascendant and m = Numerics.norm_deg midheaven in
  if polar latitude obliquity then { cusps = porphyry_cusps a m }
  else begin
    let se = Float.sin (obliquity *. deg_to_rad) in
    let ce = cos_of_sin se in
    let mr = m *. deg_to_rad in
    let sm = Float.sin mr *. ce and cm = Float.cos mr in
    let r = 1.0 /. Float.sqrt ((cm *. cm) +. (sm *. sm)) in
    let st = sm *. r and ct = cm *. r in
    let q = Float.tan (latitude *. deg_to_rad) *. se /. ce in
    (* sin, cos of θ + 30°, 60°, 120°, 150° *)
    let x = h3 *. st and y = h3 *. ct and hs = half *. st and hc = half *. ct in
    let c11 = placidus_cusp (x +. hc) (y -. hs) false q ce in
    let c12 = placidus_cusp (hs +. y) (hc -. x) true q ce in
    let c2 = placidus_cusp (y -. hs) (-.hc -. x) true q ce in
    let c3 = placidus_cusp (hc -. x) (-.y -. hs) false q ce in
    { cusps = ring a m c11 c12 c2 c3 }
  end
