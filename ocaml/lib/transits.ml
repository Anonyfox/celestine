(* Transits: a moving body against fixed natal longitudes. Spec: formal/Spec/Transits.lean
   (Spec.Transits), on the certified crossings of Spec.Search and the positions of Spec.Ephemeris.

   Every question here is about d(t) = λ(t) − L for fixed natal longitudes L:
   - a transit snapshot reads d and its rate at one instant (applying iff d/dt |sep − φ| < 0,
     [Spec.Aspects.applying_iff]);
   - orb passes, exact hits, house ingresses and shadows are crossings of λ(t) with fixed levels.
     All levels of one body (every natal point, aspect, both orientations, both orb edges) go into
     ONE crossings search ([Spec.Search.safe_step], for every level at once): the kernel is complete for every level
     of its sorted target list at once, so the passes of all pairs cost one sweep per body.
   - membership in an orb band [c − o, c + o] changes only at crossings of its edges, and the
     direction of each crossing says which side follows ([Spec.Transits.band_after_crossing]), so
     passes are assembled from the event list alone, with one position at the window's start. *)

open Ephemeris

(* ---- levels: sorted distinct longitudes with back references ---- *)

let norm x = Numerics.norm_deg x

(** Sorted distinct levels of [xs] (normalised) and, for each x, the index of its level. *)
let levels (xs : float array) =
  let n = Array.length xs in
  let ys = Array.map norm xs in
  let sorted = Array.copy ys in
  Array.sort compare sorted;
  let uniq = Array.make n 0.0 and m = ref 0 in
  Array.iter (fun y -> if !m = 0 || uniq.(!m - 1) < y then (uniq.(!m) <- y; incr m)) sorted;
  let uniq = Array.sub uniq 0 !m in
  let find y = let lo = ref 0 and hi = ref (!m - 1) in
    while !lo < !hi do let mid = (!lo + !hi) / 2 in if uniq.(mid) < y then lo := mid + 1 else hi := mid done; !lo in
  (uniq, Array.map find ys)

(** Crossings of the body's longitude with every level ([Events.aspects] against 0°). *)
let sweep b (uniq : float array) t0 t1 ~nutation =
  if Array.length uniq = 0 then { Search.times = [||]; directions = [||]; targets = [||]; values = [||]; evaluations = 0 }
  else Events.aspects b None 0.0 t0 t1 uniq ~nutation

(* ---- orb passes ---- *)

type pass = {
  point : int;  (** index of the natal longitude *)
  aspect : int;  (** index of the aspect angle *)
  enter : float;
  leave : float;
  exact : float array;
  exact_retrograde : bool array;
}

(* fold(d) ∈ [0, 180] *)
let[@inline] fold d = let d = norm d in if d > 180.0 then 360.0 -. d else d

(** Orb passes of body [b] over natal longitudes [points] for aspect angles [angles] (0–180°) with
    orbs [orbs.(j * na + k)] > 0 for point j and aspect k: maximal stretches of [t0, t1] where
    | fold(λ − L) − φ | ≤ orb that contain an exact hit (λ − L = ±φ), with their hits in time
    order. One crossings search for all levels. *)
let passes b (points : float array) (angles : float array) (orbs : float array) t0 t1 ~nutation =
  let np = Array.length points and na = Array.length angles in
  let nc = np * na in
  (* per combo: bands (centre ±φ, two unless φ ∈ {0, 180}), each with lower/upper edge and the
     exact level at its centre; 6 level slots per combo *)
  let raw = Array.make (6 * nc) 0.0 in
  for j = 0 to np - 1 do
    for k = 0 to na - 1 do
      let c = (j * na) + k in
      let l = points.(j) and a = angles.(k) and o = orbs.(c) in
      raw.(6 * c) <- l +. a; raw.((6 * c) + 1) <- l +. a -. o; raw.((6 * c) + 2) <- l +. a +. o;
      raw.((6 * c) + 3) <- l -. a; raw.((6 * c) + 4) <- l -. a -. o; raw.((6 * c) + 5) <- l -. a +. o
    done
  done;
  let uniq, at = levels raw in
  let nl = Array.length uniq in
  (* level → slots using it *)
  let users = Array.make nl [] in
  for s = (6 * nc) - 1 downto 0 do users.(at.(s)) <- s :: users.(at.(s)) done;
  let ev = sweep b uniq t0 t1 ~nutation in
  (* initial band membership from the longitude at t0 *)
  let p0 = position ~speed:false ~nutation b t0 in
  let two c = let a = angles.(c mod na) in a > 0.0 && a < 180.0 in
  let inside = Array.make (2 * nc) false in
  for c = 0 to nc - 1 do
    let d = norm (p0.longitude -. points.(c / na)) and a = angles.(c mod na) and o = orbs.(c) in
    let dev x = Float.abs (Numerics.signed_deg (d -. x)) in
    inside.(2 * c) <- dev a <= o;
    inside.((2 * c) + 1) <- two c && dev (360.0 -. a) <= o
  done;
  let enter = Array.make nc nan and hits = Array.make nc [] in
  let out = ref [] in
  let close c t =
    (match hits.(c) with
     | [] -> ()
     | hs ->
       let hs = Array.of_list (List.rev hs) in
       out := { point = c / na; aspect = c mod na; enter = enter.(c); leave = t;
                exact = Array.map fst hs; exact_retrograde = Array.map snd hs } :: !out);
    hits.(c) <- [];
    enter.(c) <- nan in
  for c = 0 to nc - 1 do if inside.(2 * c) || inside.((2 * c) + 1) then enter.(c) <- t0 done;
  let n = Array.length ev.times in
  for e = 0 to n - 1 do
    let t = ev.times.(e) and dir = ev.directions.(e) in
    List.iter (fun s ->
      let c = s / 6 and r = s mod 6 in
      let band = r / 3 and role = r mod 3 in
      if band = 0 || two c then begin
        let was = inside.(2 * c) || inside.((2 * c) + 1) in
        (match role with
         | 0 -> if was then hits.(c) <- (t, dir < 0) :: hits.(c)
         | 1 -> inside.((2 * c) + band) <- dir > 0
         | _ -> inside.((2 * c) + band) <- dir < 0);
        let now = inside.(2 * c) || inside.((2 * c) + 1) in
        if now && not was then enter.(c) <- t
        else if was && not now then close c t
      end) users.(ev.targets.(e))
  done;
  for c = 0 to nc - 1 do if inside.(2 * c) || inside.((2 * c) + 1) then close c t1 done;
  let r = Array.of_list !out in
  Array.sort (fun x y -> compare (x.exact.(0), x.point, x.aspect) (y.exact.(0), y.point, y.aspect)) r;
  r

(* ---- snapshot ---- *)

(** Transits at one instant: for body position (λ, λ̇) against natal longitudes [points], the
    best aspect (least deviation, first in [angles] order on ties) within its orb for each point:
    flat records [| point; aspect; separation; deviation; applying (1/0) |]. *)
let snapshot lon speed (points : float array) (angles : float array) (orbs : float array) =
  let na = Array.length angles in
  let out = ref [] in
  for j = Array.length points - 1 downto 0 do
    let y = Numerics.signed_deg (points.(j) -. lon) in
    let sep = Float.abs y in
    let best = ref (-1) and bd = ref 0.0 in
    for k = 0 to na - 1 do
      let dev = Float.abs (sep -. angles.(k)) in
      if dev <= orbs.((j * na) + k) && (!best < 0 || dev < !bd) then (best := k; bd := dev)
    done;
    if !best >= 0 then
      (* the natal point is fixed: relative speed −λ̇ of (L − λ) *)
      let app = Aspects.applying y (-.speed) angles.(!best) in
      out := [| float_of_int j; float_of_int !best; sep; !bd; (if app then 1.0 else 0.0) |] :: !out
  done;
  Array.of_list !out

(* ---- house ingresses ---- *)

(** House ingresses of a body over fixed cusps (12 longitudes, house i from cusp i to cusp i+1):
    [| time; house entered (1–12); house left; retrograde (1/0) |] per crossing of a cusp. A direct
    crossing of cusp i enters house i; a retrograde one enters house i − 1. *)
let house_ingresses b (cusps : float array) t0 t1 ~nutation =
  let uniq, at = levels cusps in
  let ev = sweep b uniq t0 t1 ~nutation in
  let out = ref [] in
  Array.iteri (fun e t ->
    let lv = ev.targets.(e) in
    (* the last cusp at this level bounds the house a direct crossing enters *)
    let i = ref (-1) in
    Array.iteri (fun k x -> if x = lv then i := k) at;
    let i = !i in
    if ev.directions.(e) > 0 then out := [| t; float_of_int (i + 1); float_of_int (((i + 11) mod 12) + 1); 0.0 |] :: !out
    else begin
      (* retrograde: leaves the house of the first cusp at this level, enters the one before it *)
      let f = ref 12 in
      Array.iteri (fun k x -> if x = lv && k < !f then f := k) at;
      out := [| t; float_of_int (((!f + 11) mod 12) + 1); float_of_int (!f + 1); 1.0 |] :: !out
    end) ev.times;
  Array.of_list (List.rev !out)

(* ---- retrograde periods and shadows ---- *)

type period = {
  r_jd : float;  (** station retrograde *)
  r_lon : float;
  d_jd : float;  (** station direct *)
  d_lon : float;
  pre : float;  (** pre-shadow start: last time before [r_jd] at [d_lon] *)
  post : float;  (** post-shadow end: first time after [d_jd] at [r_lon] *)
}

(* The last (first) crossing of [lv] before [t] (after [t]), in windows of growing length. *)
let rec last_before b lv t w ~nutation =
  let ev = sweep b [| norm lv |] (t -. w) t ~nutation in
  let n = Array.length ev.times in
  if n > 0 then ev.times.(n - 1) else if w > 4000.0 then nan else last_before b lv t (2.0 *. w) ~nutation

let rec first_after b lv t w ~nutation =
  let ev = sweep b [| norm lv |] t (t +. w) ~nutation in
  if Array.length ev.times > 0 then ev.times.(0) else if w > 4000.0 then nan else first_after b lv t (2.0 *. w) ~nutation

(** Retrograde periods overlapping [t0, t1] (station retrograde ≤ t1, station direct ≥ t0), with
    the stations' longitudes and the shadow ([Spec.Transits.shadow]): from the last time before
    the retrograde station that the body stood at the direct station's longitude to the first time
    after the direct station that it regains the retrograde station's longitude. *)
let retrograde_periods b t0 t1 ~nutation =
  (* a retrograde lasts under 170 days for every body with stations; pad the window by that *)
  let pad = 200.0 in
  let lo, hi = domain b in
  let a = Float.max (t0 -. pad) (j2000 +. lo) and z = Float.min (t1 +. pad) (j2000 +. hi) in
  let ev = Events.stations b a z ~nutation in
  let out = ref [] in
  let n = Array.length ev.times in
  for k = 0 to n - 2 do
    if ev.directions.(k) < 0 && ev.directions.(k + 1) > 0 then begin
      let r = ev.times.(k) and d = ev.times.(k + 1) in
      if r <= t1 && d >= t0 then begin
        let rl = ev.values.(k) and dl = ev.values.(k + 1) in
        let w = Float.max 30.0 (2.0 *. (d -. r)) in
        out := { r_jd = r; r_lon = rl; d_jd = d; d_lon = dl;
                 pre = last_before b dl r w ~nutation; post = first_after b rl d w ~nutation } :: !out
      end
    end
  done;
  Array.of_list (List.rev !out)

(* ---- next exact aspect ---- *)

(** The first exact hit after [t] of body [b] at a fixed longitude with aspect [angle], within
    [max_days] (searched in windows of a year, then doubling), or nan. *)
let next_exact b fixed angle t max_days ~nutation =
  let ls, _ = levels [| fixed +. angle; fixed -. angle |] in
  let lo, hi = domain b in
  let stop = Float.min (t +. max_days) (j2000 +. hi) in
  let rec go a w =
    if a >= stop || a < j2000 +. lo then nan
    else
      let z = Float.min stop (a +. w) in
      let ev = sweep b ls a z ~nutation in
      if Array.length ev.times > 0 then ev.times.(0) else go z (2.0 *. w) in
  go t 365.0

(* JS-facing entries (bodies by index in Ephemeris.bodies) *)
let body i = Array.unsafe_get bodies i
let passes_at (i : int) points angles orbs t0 t1 nutation = passes (body i) points angles orbs t0 t1 ~nutation
let house_ingresses_at (i : int) cusps t0 t1 nutation = house_ingresses (body i) cusps t0 t1 ~nutation
let retrograde_periods_at (i : int) t0 t1 nutation = retrograde_periods (body i) t0 t1 ~nutation
let next_exact_at (i : int) fixed angle t max_days nutation = next_exact (body i) fixed angle t max_days ~nutation
let snapshot_at lon speed points angles orbs = snapshot lon speed points angles orbs
