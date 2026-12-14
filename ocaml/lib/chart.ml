(* Chart: one moment, one place. Spec: formal/Spec/Chart.lean (Spec.Chart).

   Composition only: positions of every requested body at one TT (Ephemeris.positions shares the
   frame of date and Earth's state), sidereal time and obliquity at the same instant (mean, or
   apparent sidereal time and true obliquity with [nutation], matching the bodies' frame), the
   angles and cusps of Spec.Houses, the sect test of [Spec.Chart.ecliptic_altitude_sine] and the
   lots of [Spec.Chart.fortune_spirit_reflect]. Degrees throughout. *)

type body = Ephemeris.body

(** House systems by index: placidus, koch, equal, whole-sign, porphyry, regiomontanus, campanus. *)
let system_names = [| "placidus"; "koch"; "equal"; "whole-sign"; "porphyry"; "regiomontanus"; "campanus" |]

(** The system actually used: Placidus and Koch are undefined inside the polar circles
    (|φ| ≥ 90° − ε, Spec.Houses.nonpolar_q), where Houses gives Porphyry. *)
let system_used system latitude obliquity =
  if (system = 0 || system = 1) && Houses.polar latitude obliquity then 4 else system

let cusps system asc mc latitude obliquity =
  (match system with
   | 0 -> Houses.placidus asc mc latitude obliquity
   | 1 -> Houses.koch asc mc latitude obliquity
   | 2 -> Houses.equal asc
   | 3 -> Houses.whole_sign asc
   | 4 -> Houses.porphyry asc mc
   | 5 -> Houses.regiomontanus asc mc latitude obliquity
   | _ -> Houses.campanus asc mc latitude obliquity).cusps

(* forward arc from c to x in [0, 360) (Spec.Chart.fwd) *)
let[@inline] fwd c x = let d = x -. c in if d >= 0.0 then (if d >= 360.0 then Numerics.norm_deg d else d) else Numerics.norm_deg d

(** House 1–12 of longitude [x]: the half-open arc [cᵢ, cᵢ₊₁) ([Spec.Chart.house_unique]);
    1 if the cusps are degenerate. *)
let house_of (c : float array) x =
  let h = ref 0 and i = ref 0 in
  while !h = 0 && !i < 12 do
    let a = Array.unsafe_get c !i and b = Array.unsafe_get c ((!i + 1) mod 12) in
    if fwd a x < fwd a b then h := !i + 1;
    incr i
  done;
  if !h = 0 then 1 else !h

(** Sect: the Sun's centre above the horizon, z·s > 0 with the zenith z of local sidereal time
    [lst], latitude [lat] and obliquity [eps] in the ecliptic frame ([Spec.Chart.zenith_unit]) and
    the Sun's direction s from its ecliptic longitude and latitude. *)
let is_day lst lat eps (sun : Ephemeris.position) =
  let r = Numerics.deg_to_rad in
  let st = Float.sin (lst *. r) and ct = Float.cos (lst *. r) in
  let sf = Float.sin (lat *. r) and cf = Float.cos (lat *. r) in
  let se = Float.sin (eps *. r) and ce = Float.cos (eps *. r) in
  let zx = cf *. ct and zy = (cf *. st *. ce) +. (sf *. se) and zz = (sf *. ce) -. (cf *. st *. se) in
  let l = sun.longitude *. r and b = sun.latitude *. r in
  let cb = Float.cos b in
  (zx *. cb *. Float.cos l) +. (zy *. cb *. Float.sin l) +. (zz *. Float.sin b) > 0.0

(** Fortune and Spirit ([Spec.Chart.lot_night_reflect]): by day A + ☾ − ☉ and A + ☉ − ☾. *)
let lots asc sun moon day =
  let f = Numerics.norm_deg (asc +. moon -. sun) and s = Numerics.norm_deg (asc +. sun -. moon) in
  if day then [| f; s |] else [| s; f |]

(** Sidereal angle and obliquity of a chart: mean sidereal time and mean obliquity, or apparent
    sidereal time and true obliquity ([nutation]). [jd_ut] drives the Earth's rotation, [jd_tt]
    the rest (Spec.Frames). *)
let frame jd_tt jd_ut east ~nutation =
  if nutation then
    let gast, eps = Frames.apparent_frame jd_ut jd_tt in
    (Frames.local_sidereal_time gast east, eps)
  else (Frames.local_sidereal_time (Frames.gmst jd_ut) east, Frames.mean_obliquity jd_tt)

type core = {
  positions : Ephemeris.position array;  (** requested bodies, in order *)
  houses : int array;  (** house of each requested body *)
  lst : float;
  obliquity : float;
  ascendant : float;
  midheaven : float;
  system : int;  (** the system used *)
  cusps : float array;
  day : bool;
  lots : float array;  (** Fortune, Spirit *)
  lot_houses : int array;
}

let index_of (bs : body array) b =
  let k = ref (-1) in
  Array.iteri (fun i x -> if !k < 0 && x = b then k := i) bs;
  !k

(** The chart's numbers: bodies [bs] at TT [jd_tt] (UT [jd_ut]) for latitude [lat] and east
    longitude [east], house system index [system]. The Sun and the Moon are evaluated for sect and
    lots when not requested. *)
let compute (bs : body array) jd_tt jd_ut lat east system ~nutation =
  let ps = Ephemeris.positions ~speed:true ~nutation bs jd_tt in
  let lst, eps = frame jd_tt jd_ut east ~nutation in
  let an = Houses.angles lst eps lat in
  let used = system_used system lat eps in
  let cs = cusps used an.ascendant an.midheaven lat eps in
  let pick b = let k = index_of bs b in
    if k >= 0 then Array.unsafe_get ps k else Ephemeris.position ~speed:false ~nutation b jd_tt in
  let sun = pick Ephemeris.Sun and moon = pick Ephemeris.Moon in
  let day = is_day lst lat eps sun in
  let ls = lots an.ascendant sun.longitude moon.longitude day in
  {
    positions = ps;
    houses = Array.map (fun (p : Ephemeris.position) -> house_of cs p.longitude) ps;
    lst; obliquity = eps; ascendant = an.ascendant; midheaven = an.midheaven;
    system = used; cusps = cs; day; lots = ls;
    lot_houses = [| house_of cs ls.(0); house_of cs ls.(1) |];
  }

(* JS-facing entry (bodies by index in Ephemeris.bodies) *)
let compute_at (is : int array) jd_tt jd_ut lat east system nutation =
  compute (Array.map (fun i -> Array.unsafe_get Ephemeris.bodies i) is) jd_tt jd_ut lat east system ~nutation
