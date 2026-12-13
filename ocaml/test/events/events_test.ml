(* Module 11 exam (phase A): lunar phases and seasons vs USNO 1900–2100 (one-to-one, UT through
   module 2's ΔT), and phases, seasons, ingresses, aspects and stations vs JPL Horizons (TT, true
   and mean equinox of date). USNO times are compared through 2025 against main's measured errors
   for those years (phases 50.0 s, seasons 39.6 s; fixtures README): after 2025 USNO's UT carries
   its own ΔT extrapolation (≈ 115 s in 2100; module 2 predicts more), a prediction choice that
   is reported but not an event-geometry error. Horizons comparisons are in TT. *)
open Celestine

let failures = ref 0
let check name ok = if not ok then (incr failures; Printf.printf "FAIL %s\n" name)
let fx f = Yojson.Safe.from_file ("../fixtures/events/" ^ f)
let num = function `Float x -> x | `Int i -> float_of_int i | _ -> nan
let field k = function `Assoc l -> (try List.assoc k l with Not_found -> `Null) | _ -> `Null
let str = function `String s -> s | _ -> ""
let rms xs = sqrt (List.fold_left (fun a x -> a +. (x *. x)) 0.0 xs /. float_of_int (max 1 (List.length xs)))
let maxabs xs = List.fold_left (fun a x -> Float.max a (Float.abs x)) 0.0 xs
let wrap x = x -. (360.0 *. Float.round (x /. 360.0))
(* The fixtures' frame of date is IAU 1976 precession with the IAU 1980 obliquity (Horizons
   quantity 31, as in module 5's exam); ours is derived from the model (≈ IAU 2006), ≈ 0.3″/century
   apart. [frame_offset jd lon] is (our longitude − theirs) for an ecliptic point, by the same
   rotation as module 5's exam: frame-dependent events (seasons, ingresses) are also reported with
   the reference moved by offset/speed, separating positions from conventions. *)
let frame_offset jd lon =
  let as_ = Float.pi /. 648000.0 and d2r = Float.pi /. 180.0 in
  let t = (jd -. 2451545.0) /. 36525.0 in
  let zeta = ((2306.2181 *. t) +. (0.30188 *. t *. t) +. (0.017998 *. t *. t *. t)) *. as_
  and z = ((2306.2181 *. t) +. (1.09468 *. t *. t) +. (0.018203 *. t *. t *. t)) *. as_
  and theta = ((2004.3109 *. t) -. (0.42665 *. t *. t) -. (0.041833 *. t *. t *. t)) *. as_
  and eps = (84381.448 -. (46.815 *. t) -. (0.00059 *. t *. t) +. (0.001813 *. t *. t *. t)) *. as_ in
  let r1 a (x, y, z) = (x, (cos a *. y) +. (sin a *. z), (-.sin a *. y) +. (cos a *. z)) in
  let r2 a (x, y, z) = ((cos a *. x) -. (sin a *. z), y, (sin a *. x) +. (cos a *. z)) in
  let r3 a (x, y, z) = ((cos a *. x) +. (sin a *. y), (-.sin a *. x) +. (cos a *. y), z) in
  let l = lon *. d2r in
  let x = r3 zeta (r2 (-.theta) (r3 z (r1 (-.eps) (cos l, sin l, 0.0)))) in
  let horner c = Array.fold_right (fun a acc -> a +. (t *. acc)) c 0.0 in
  let g = horner Celestine.Frames_data.fw_gamma *. as_ and ph = horner Celestine.Frames_data.fw_phi *. as_
  and ps = horner Celestine.Frames_data.fw_psi *. as_ in
  let (x, y, _) = r3 (-.ps) (r1 ph (r3 g x)) in
  wrap ((Float.atan2 y x /. d2r) -. lon)

let body_of name = let i = ref (-1) in Array.iteri (fun j n -> if n = name then i := j) Ephemeris.body_names; Ephemeris.bodies.(!i)

let () =
  print_string "| Event | reference | events | max | RMS | main max |\n|---|---|---:|---:|---:|---:|\n";
  (* ---- USNO, one-to-one over 1900–2100, UT ---- *)
  let usno file find main_max =
    let rows = match fx file with `Assoc ys -> List.concat_map (fun (_, v) -> match v with `List l -> l | _ -> []) ys | _ -> [] in
    let refs = List.map (function `List [ a; b ] -> (num a, int_of_float (num b)) | _ -> (nan, -1)) rows in
    let refs = List.sort compare refs in
    let t0 = fst (List.hd refs) -. 2.0 and t1 = fst (List.nth refs (List.length refs - 1)) +. 2.0 in
    let (ev : Search.events) = find (Delta_t.to_tt t0) (Delta_t.to_tt t1) in
    let ours = Array.to_list (Array.mapi (fun k t -> (Events.to_ut t, ev.targets.(k))) ev.times) in
    let ok = List.length ours = List.length refs && List.for_all2 (fun (_, a) (_, b) -> a = b) ours refs in
    let pairs = if ok then List.map2 (fun (a, _) (b, _) -> (b, (a -. b) *. 86400.0)) ours refs else [] in
    let observed = List.filter_map (fun (t, e) -> if t < 2461041.5 then Some e else None) pairs
    and future = List.filter_map (fun (t, e) -> if t >= 2461041.5 then Some e else None) pairs in
    Printf.printf "| %s 1900–2025 | USNO UT | %d (%d) | %.1f s | %.1f s | %.1f s |\n" file (List.length observed) (List.length refs) (maxabs observed) (rms observed) main_max;
    Printf.printf "| %s 2026–2100 | USNO UT (ΔT extrapolations differ) | %d | %.1f s | %.1f s | |\n" file (List.length future) (maxabs future) (rms future);
    check (file ^ " one-to-one") ok;
    check (file ^ " beats main (observed ΔT)") (maxabs observed < main_max) in
  usno "usno-phases.json" (fun a b -> Events.lunar_phases a b [| 0.0; 90.0; 180.0; 270.0 |] ~nutation:false) 50.0;
  usno "usno-seasons.json" Events.seasons 39.6;
  (* ---- Horizons events, TT, ±0.2 d around the reference ---- *)
  let events = match fx "horizons-events.json" with `List l -> l | _ -> [] in
  let near (ev : Search.events) t =
    Array.fold_left (fun best x -> if Float.is_nan best || Float.abs (x -. t) < Float.abs (best -. t) then x else best) nan ev.times in
  let table = Hashtbl.create 32 in
  let add key v = Hashtbl.replace table key (v :: Option.value (Hashtbl.find_opt table key) ~default:[]) in
  List.iter (fun e ->
    let kind = str (field "kind" e) and jd = num (field "jd" e) and jdm = num (field "jdMean" e) in
    let a = jd -. 0.2 and b = jd +. 0.2 in
    match kind with
    | "phase" ->
      let ang = num (field "angle" e) in
      let ev = Events.lunar_phases a b [| ang |] ~nutation:false in
      add "phase Moon (relative)" ((near ev jd -. jd) *. 86400.0)
    | "season" ->
      let ev = Events.seasons a b in
      add "season Sun true" ((near ev jd -. jd) *. 86400.0);
      let ang = num (field "angle" e) in
      let sp = (Ephemeris.position Ephemeris.Sun jd).longitude_speed in
      let shifted = jd -. (frame_offset jd ang /. sp) in
      add "season Sun true, frame-corrected" ((near ev jd -. shifted) *. 86400.0);
      let ang = num (field "angle" e) in
      let evm = Search.crossings ~f:(Events.longitude Ephemeris.Sun ~nutation:false) ~targets:[| ang |] ~periodic:true
          ~t0:(jdm -. 0.2) ~t1:(jdm +. 0.2) ~curvature:0.001 ~rate_error:1e-5 ~tol:1e-6 in
      add "season Sun mean" ((near evm jdm -. jdm) *. 86400.0);
      let shiftedm = jdm -. (frame_offset jdm ang /. sp) in
      add "season Sun mean, frame-corrected" ((near evm jdm -. shiftedm) *. 86400.0)
    | "ingress" ->
      let b' = body_of (str (field "body" e)) in
      List.iter (fun (frame, nut, r) ->
        if r = r then begin
          let ev = Events.ingresses b' (r -. 0.2) (r +. 0.2) ~nutation:nut in
          let dt = near ev r -. r in
          let sp = Float.abs (Ephemeris.position b' r).longitude_speed in
          add (Printf.sprintf "ingress %s %s (″)" (str (field "body" e)) frame) (dt *. sp *. 3600.0);
          let ang = num (field "angle" e) in
          let sgn = (Ephemeris.position b' r).longitude_speed in
          add (Printf.sprintf "ingress %s %s, frame-corrected (″)" (str (field "body" e)) frame)
            (((near ev r -. r) *. sgn +. frame_offset r ang) *. 3600.0)
        end) [ ("true", true, jd); ("mean", false, jdm) ]
    | "aspect" ->
      let b' = body_of (str (field "body" e)) and ang = num (field "angle" e) in
      let ang = Float.rem (ang +. 720.0) 360.0 in
      (match field "targetBody" e with
       | `String t ->
         let ev = Events.aspects b' (Some (body_of t)) 0.0 a b [| ang |] ~nutation:false in
         add (Printf.sprintf "aspect %s" (str (field "body" e))) ((near ev jd -. jd) *. 86400.0)
       | _ ->
         let fixed = num (field "fixed" e) in
         let ev = Events.aspects b' None fixed (jdm -. 0.2) (jdm +. 0.2) [| ang |] ~nutation:false in
         add "aspect Mercury fixed mean" ((near ev jdm -. jdm) *. 86400.0);
         let evt = Events.aspects b' None fixed a b [| ang |] ~nutation:true in
         add "aspect Mercury fixed true" ((near evt jd -. jd) *. 86400.0))
    | _ -> ()) events;
  let keys = List.sort compare (Hashtbl.fold (fun k _ acc -> k :: acc) table []) in
  List.iter (fun k ->
    let xs = Hashtbl.find table k in
    Printf.printf "| %s | Horizons TT | %d | %.3f | %.3f | |\n" k (List.length xs) (maxabs xs) (rms xs);
    check (k ^ " found") (List.for_all (fun x -> x = x) xs)) keys;
  (* beat main's measured maxima (fixtures README); frame-dependent events after removing the
     IAU 1976 convention (module 5's exam convention) *)
  let worst k = maxabs (Option.value (Hashtbl.find_opt table k) ~default:[ infinity ]) in
  List.iter (fun (k, main) -> check (k ^ " beats main") (worst k < main))
    [ ("phase Moon (relative)", 14.531); ("season Sun true, frame-corrected", 7.506); ("season Sun mean, frame-corrected", 7.724);
      ("aspect Moon", 7.982); ("aspect Sun", 17.167); ("aspect Mars", 65.333); ("aspect Jupiter", 369.214);
      ("aspect Mercury", 54.144); ("aspect Mercury fixed mean", 28.776); ("aspect Mercury fixed true", 28.191) ];
  List.iter (fun (b, (mt, mm)) ->
    check (b ^ " ingress true beats main") (worst (Printf.sprintf "ingress %s true, frame-corrected (″)" b) < mt);
    check (b ^ " ingress mean beats main") (worst (Printf.sprintf "ingress %s mean, frame-corrected (″)" b) < mm))
    [ ("Sun", (0.290, 0.277)); ("Moon", (6.770, 6.782)); ("Mercury", (0.347, 0.363)); ("Venus", (0.486, 0.495));
      ("Mars", (1.256, 1.245)); ("Jupiter", (1.275, 1.263)); ("Saturn", (0.728, 0.714)); ("Uranus", (2.178, 2.141));
      ("Neptune", (2.663, 2.659)); ("Pluto", (3.229, 3.223)) ];
  (* ---- stations vs Horizons quartic fits, true and mean ---- *)
  let st = match fx "horizons-stations.json" with `List l -> l | _ -> [] in
  let stab = Hashtbl.create 16 in
  List.iter (fun e ->
    let name = str (field "body" e) in
    let b' = body_of name in
    List.iter (fun (frame, nut, r) ->
      let ev = Events.stations b' (r -. 3.0) (r +. 3.0) ~nutation:nut in
      let k = name ^ " " ^ frame in
      Hashtbl.replace stab k (((near ev r -. r) *. 1440.0) :: Option.value (Hashtbl.find_opt stab k) ~default:[]))
      [ ("true", true, num (field "jd" e)); ("mean", false, num (field "jdMean" e)) ]) st;
  List.iter (fun k ->
    let xs = Hashtbl.find stab k in
    Printf.printf "| station %s (min) | Horizons TT | %d | %.2f | %.2f | |\n" k (List.length xs) (maxabs xs) (rms xs);
    check ("station " ^ k ^ " found") (List.for_all (fun x -> x = x) xs))
    (List.sort compare (Hashtbl.fold (fun k _ acc -> k :: acc) stab []));
  if !failures > 0 then exit 1
