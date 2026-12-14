(* Progressions and directions. Spec: formal/Spec/Progressions.lean (Spec.Progressions).

   The progressed sky is the real sky at p(t) = b + (t − b)/k ([Spec.Progressions.prog]); k is the
   tropical year (secondary), the tropical month (tertiary) or their ratio (minor), both derived
   from module 4's mean arguments: Y = 360° / L̇☉ with L☉ = F + Ω − D, M = 360° / L̇☾ with
   L☾ = F + Ω. Solar-arc directions move every natal longitude by A(t) = λ☉(p) − λ☉(b) (secondary
   p). Progressed events are module 11/12 searches on the progressed window, mapped back by
   [Spec.Progressions.progressed_inverse]; directed events are crossings of the progressed Sun
   with fixed levels ([Spec.Progressions.solar_arc_level]). Degrees and TT Julian Dates. *)

open Ephemeris

(* L̇ in arcsec per Julian century: the linear coefficients of the derived arguments *)
let sun_rate = Frames_data.arg_f.(1) +. Frames_data.arg_om.(1) -. Frames_data.arg_d.(1)
let moon_rate = Frames_data.arg_f.(1) +. Frames_data.arg_om.(1)

(** Tropical year and tropical month in days. *)
let year_days = 1296000.0 *. 36525.0 /. sun_rate
let month_days = 1296000.0 *. 36525.0 /. moon_rate

(** The Sun's mean motion in degrees per day (the Naibod rate per progressed day). *)
let naibod = sun_rate /. 36525.0 /. 3600.0

(** Real days per progressed day: 0 secondary, 1 tertiary, 2 minor (3, solar arc, reads the
    secondary sky). *)
let rate kind = match kind with 1 -> month_days | 2 -> year_days /. month_days | _ -> year_days

let prog b k t = b +. ((t -. b) /. k)
let real b k q = b +. (k *. (q -. b))

(** Lifted arc λ(q) − λ(b) of a body ([Spec.Progressions.arc_lift]): the signed difference plus
    360° per net upward crossing of the natal place's opposite point between b and q. *)
let arc body lb lq b q ~nutation =
  let s = Numerics.signed_deg (lq -. lb) in
  if q = b then s
  else
    let a = Float.min b q and z = Float.max b q in
    let ev = Transits.sweep body [| Numerics.norm_deg (lb +. 180.0) |] a z ~nutation in
    let w = Array.fold_left ( + ) 0 ev.directions in
    s +. (360.0 *. float_of_int (if q >= b then w else -w))

(** Right ascension (degrees) of an ecliptic direction for obliquity [eps]. *)
let right_ascension (p : position) eps =
  let r = Numerics.deg_to_rad in
  let l = p.longitude *. r and be = p.latitude *. r and e = eps *. r in
  Numerics.norm_deg (Float.atan2 ((Float.sin l *. Float.cos e) -. (Float.tan be *. Float.sin e)) (Float.cos l) /. r)

let obliquity jd ~nutation = if nutation then Frames.true_obliquity jd else Frames.mean_obliquity jd

type state = {
  q : float;  (** progressed time *)
  solar_arc : float;  (** λ☉(q_secondary) − λ☉(b), lifted *)
  positions : position array;  (** progressed (or directed) positions *)
  arcs : float array;  (** lifted arc of each body from its natal place *)
  natal_retrograde : bool array;
  asc : float;
  mc : float;
  ramc : float;
}

(** The progressed (kind 0–2) or directed (kind 3) state at real time [t] of bodies [bs] for a
    natal moment [b] with natal RAMC [ramc_n], obliquity [eps_n] and latitude [lat]; angles by
    [method]: 0 solar arc in longitude, 1 solar arc in right ascension, 2 Naibod. *)
let state (bs : body array) b t kind ramc_n eps_n lat meth ~nutation =
  let k = rate kind in
  let q = prog b k t in
  let qs = prog b year_days t in
  let sun_b = position ~speed:false ~nutation Sun b and sun_q = position ~speed:false ~nutation Sun qs in
  let sa = arc Sun sun_b.longitude sun_q.longitude b qs ~nutation in
  let natal = positions ~speed:true ~nutation bs b in
  let ps, arcs =
    if kind = 3 then
      (Array.map (fun (p : position) -> { p with longitude = Numerics.norm_deg (p.longitude +. sa); longitude_speed = 0.0; is_retrograde = false }) natal,
       Array.map (fun _ -> sa) natal)
    else
      let ps = positions ~speed:true ~nutation bs q in
      (ps, Array.mapi (fun i (p : position) -> arc bs.(i) natal.(i).longitude p.longitude b q ~nutation) ps) in
  let ramc =
    match meth with
    | 1 ->
      let a0 = right_ascension sun_b (obliquity b ~nutation) and a1 = right_ascension sun_q (obliquity qs ~nutation) in
      (* the Sun's RA advances with its longitude: lift by the longitude arc's whole turns *)
      ramc_n +. Numerics.signed_deg (a1 -. a0) +. (360.0 *. Float.round ((sa -. Numerics.signed_deg (a1 -. a0)) /. 360.0))
    | 2 -> ramc_n +. (naibod *. (q -. b))
    | _ -> ramc_n in
  let asc, mc =
    if meth = 0 then
      let an = Houses.angles ramc_n eps_n lat in
      (Numerics.norm_deg (an.ascendant +. sa), Numerics.norm_deg (an.midheaven +. sa))
    else let an = Houses.angles (Numerics.norm_deg ramc) eps_n lat in (an.ascendant, an.midheaven) in
  { q; solar_arc = sa; positions = ps; arcs; natal_retrograde = Array.map (fun (p : position) -> p.is_retrograde) natal;
    asc; mc; ramc = Numerics.norm_deg ramc }

(* ---- events on the progressed axis ---- *)

(** Map the times of an event list from progressed to real time. *)
let map_times b k (ev : Search.events) = { ev with times = Array.map (real b k) ev.times }

let ingresses body b kind t0 t1 ~nutation =
  let k = rate kind in map_times b k (Events.ingresses body (prog b k t0) (prog b k t1) ~nutation)

let stations body b kind t0 t1 ~nutation =
  let k = rate kind in map_times b k (Events.stations body (prog b k t0) (prog b k t1) ~nutation)

let lunar_phases b kind t0 t1 (angles : float array) ~nutation =
  let k = rate kind in map_times b k (Events.lunar_phases (prog b k t0) (prog b k t1) angles ~nutation)

let map_passes b k (ps : Transits.pass array) =
  Array.map (fun (p : Transits.pass) -> { p with enter = real b k p.enter; leave = real b k p.leave; exact = Array.map (real b k) p.exact }) ps

(** Progressed-to-natal aspect passes ([Transits.passes] on the progressed window). *)
let passes body b kind points angles orbs t0 t1 ~nutation =
  let k = rate kind in map_passes b k (Transits.passes body points angles orbs (prog b k t0) (prog b k t1) ~nutation)

(** Directed-to-natal aspect passes: directed body x (natal longitude [directed.(i)]) against
    natal longitude L_j is the progressed Sun against the synthetic point λ☉(b) + L_j − x
    ([Spec.Progressions.solar_arc_level]); point index i * |points| + j. *)
let directed_passes b (directed : float array) (points : float array) angles orbs t0 t1 ~nutation =
  let sun_b = (position ~speed:false ~nutation Sun b).longitude in
  let np = Array.length points in
  let synth = Array.init (Array.length directed * np) (fun c -> Numerics.norm_deg (sun_b +. points.(c mod np) -. directed.(c / np))) in
  map_passes b year_days (Transits.passes Sun synth angles orbs (prog b year_days t0) (prog b year_days t1) ~nutation)

(** Directed sign ingresses: x + A crosses 30m when the progressed Sun crosses λ☉(b) + 30m − x.
    [| real time; body index; sign entered; direction |] in time order. *)
let directed_ingresses b (directed : float array) t0 t1 ~nutation =
  let sun_b = (position ~speed:false ~nutation Sun b).longitude in
  let n = Array.length directed in
  let raw = Array.init (12 * n) (fun c -> sun_b +. (30.0 *. float_of_int (c mod 12)) -. directed.(c / 12)) in
  let uniq, at = Transits.levels raw in
  let ev = Transits.sweep Sun uniq (prog b year_days t0) (prog b year_days t1) ~nutation in
  let out = ref [] in
  Array.iteri (fun e q ->
    Array.iteri (fun c lv ->
      if lv = ev.targets.(e) then begin
        let m = c mod 12 and d = ev.directions.(e) in
        let s = if d > 0 then m else (m + 11) mod 12 in
        out := [| real b year_days q; float_of_int (c / 12); float_of_int s; float_of_int d |] :: !out
      end) at) ev.times;
  Array.of_list (List.rev !out)

(* JS-facing entries (bodies by index in Ephemeris.bodies) *)
let body i = Array.unsafe_get bodies i
let state_at (is : int array) b t kind ramc eps lat meth nutation = state (Array.map body is) b t kind ramc eps lat meth ~nutation
let ingresses_at (i : int) b kind t0 t1 nutation = ingresses (body i) b kind t0 t1 ~nutation
let stations_at (i : int) b kind t0 t1 nutation = stations (body i) b kind t0 t1 ~nutation
let lunar_phases_at b kind t0 t1 angles nutation = lunar_phases b kind t0 t1 angles ~nutation
let passes_at (i : int) b kind points angles orbs t0 t1 nutation = passes (body i) b kind points angles orbs t0 t1 ~nutation
let directed_passes_at b directed points angles orbs t0 t1 nutation = directed_passes b directed points angles orbs t0 t1 ~nutation
let directed_ingresses_at b directed t0 t1 nutation = directed_ingresses b directed t0 t1 ~nutation
let rate_at kind = rate kind
let prog_at b kind t = prog b (rate kind) t
