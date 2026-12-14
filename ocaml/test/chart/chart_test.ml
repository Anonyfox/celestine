(* Module 12 exam (charts). Horizons (fixtures/chart/horizons-charts.json): apparent ecliptic
   longitudes of Sun … Pluto and the local apparent sidereal time at 40 seeded birth moments given
   in UT, 1800–2024, at places between ±65° latitude. The chart runs its whole chain from that UT
   (ΔT of module 2 → TT → positions in the true ecliptic and equinox of date; UT → apparent sidereal
   time). Horizons' frame of date is IAU 1976 precession with the IAU 1980 obliquity; ours is
   derived from the model (≈ IAU 2006), so the reference is rotated into ours first (module 5's
   correction, here for points off the ecliptic). Horizons reads UT as UT1 before 1962 and as UTC
   after: modern sidereal times then carry DUT1 (|UT1 − UTC| < 0.9 s, ≤ 13.5″), which no model can
   predict and which main ignores as well; they are reported apart.

   Composition identities (random charts): the sect test agrees with "Sun in houses 7–12" wherever
   the Sun is not within its own latitude's reach of the horizon, lots reflect in the ascendant,
   every longitude lies in exactly the house house_of returns. *)
open Celestine

let failures = ref 0
let check name ok = if not ok then (incr failures; Printf.printf "FAIL %s\n" name)
let num = function `Float x -> x | `Int i -> float_of_int i | _ -> nan
let field k = function `Assoc l -> (try List.assoc k l with Not_found -> `Null) | _ -> `Null
let wrap x = x -. (360.0 *. Float.round (x /. 360.0))

(* (our longitude − theirs) for a direction (lon, lat) of the IAU 1976/1980 frame of date *)
let frame_offset jd lon lat =
  let as_ = Float.pi /. 648000.0 and d2r = Float.pi /. 180.0 in
  let t = (jd -. 2451545.0) /. 36525.0 in
  let zeta = ((2306.2181 *. t) +. (0.30188 *. t *. t) +. (0.017998 *. t *. t *. t)) *. as_
  and z = ((2306.2181 *. t) +. (1.09468 *. t *. t) +. (0.018203 *. t *. t *. t)) *. as_
  and theta = ((2004.3109 *. t) -. (0.42665 *. t *. t) -. (0.041833 *. t *. t *. t)) *. as_
  and eps = (84381.448 -. (46.815 *. t) -. (0.00059 *. t *. t) +. (0.001813 *. t *. t *. t)) *. as_ in
  let r1 a (x, y, z) = (x, (cos a *. y) +. (sin a *. z), (-.sin a *. y) +. (cos a *. z)) in
  let r2 a (x, y, z) = ((cos a *. x) -. (sin a *. z), y, (sin a *. x) +. (cos a *. z)) in
  let r3 a (x, y, z) = ((cos a *. x) +. (sin a *. y), (-.sin a *. x) +. (cos a *. y), z) in
  let l = lon *. d2r and b = lat *. d2r in
  let x = r3 zeta (r2 (-.theta) (r3 z (r1 (-.eps) (cos b *. cos l, cos b *. sin l, sin b)))) in
  let horner c = Array.fold_right (fun a acc -> a +. (t *. acc)) c 0.0 in
  let g = horner Frames_data.fw_gamma *. as_ and ph = horner Frames_data.fw_phi *. as_
  and ps = horner Frames_data.fw_psi *. as_ in
  let (x, y, _) = r3 (-.ps) (r1 ph (r3 g x)) in
  wrap ((Float.atan2 y x /. d2r) -. lon)

let names = [| "Sun"; "Moon"; "Mercury"; "Venus"; "Mars"; "Jupiter"; "Saturn"; "Uranus"; "Neptune"; "Pluto" |]
let bodies = Array.sub Ephemeris.bodies 0 10

(* main's maxima on the same rows, same corrections (measured once with dist/chart, 2026-12-14;
   main's input rounded to the minute, its bodies at our TT through its deltaT option and its mean
   sidereal time moved by the remaining seconds and the equation of the equinoxes) *)
let main_max = [
    ("Jupiter 1800–1899 (″)", 1.181);
    ("Jupiter 1900–2024 (″)", 1.528);
    ("Mars 1800–1899 (″)", 0.737);
    ("Mars 1900–2024 (″)", 0.845);
    ("Mercury 1800–1899 (″)", 1.494);
    ("Mercury 1900–2024 (″)", 0.846);
    ("Moon 1800–1899 (″)", 11.927);
    ("Moon 1900–2024 (″)", 7.302);
    ("Neptune 1800–1899 (″)", 2.953);
    ("Neptune 1900–2024 (″)", 1.622);
    ("Pluto 1800–1899 (″)", 1957.138);
    ("Pluto 1900–2024 (″)", 0.819);
    ("Saturn 1800–1899 (″)", 2.208);
    ("Saturn 1900–2024 (″)", 1.840);
    ("Sun 1800–1899 (″)", 0.975);
    ("Sun 1900–2024 (″)", 0.463);
    ("Uranus 1800–1899 (″)", 0.508);
    ("Uranus 1900–2024 (″)", 2.282);
    ("Venus 1800–1899 (″)", 0.986);
    ("Venus 1900–2024 (″)", 0.610);
    ("sidereal time UT = UT1 (to 1961) (″)", 0.425);
    ("sidereal time UT = UTC (1962–), incl. DUT1 (″)", 9.914);
  ]

(* Rows where main is closer by less than the module 5 accuracy of the body over 1800–2200
   (ephemeris exam: Uranus 1.314″, Pluto 1.156″, the model's limit; on these few charts main's
   theory happens to land nearer): checked against that accuracy. Sidereal time: Horizons applies
   the IAU 1982 GMST with the IAU 1980 equation of the equinoxes, which main copies; ours is the
   IAU 2006-consistent one derived in module 4, so it is checked against the IAU 2006 formula
   (gmst06 polynomial on our ERA) within module 4's exam bound over 1800–2200 (0.1308″: the
   derived origin and precession rate, docs/frames.md), and its distance to Horizons within the
   IAU 2006 formula's own distance plus that bound. *)
let gmst_bound = 0.1308
let module5 = [ ("Uranus 1800–1899 (″)", 1.314); ("Pluto 1900–2024 (″)", 1.156) ]

(* IAU 2006 GMST (Capitaine et al. 2005, ERFA gmst06) plus our equation of the equinoxes *)
let gast06 jd_ut jd_tt =
  let t = (jd_tt -. 2451545.0) /. 36525.0 in
  let p = (0.014506 +. (t *. (4612.156534 +. (t *. (1.3915817 +. (t *. (-0.00000044 +. (t *. (-0.000029956 +. (t *. -0.0000000368)))))))))) /. 3600.0 in
  let eps = Frames.mean_obliquity jd_tt *. Float.pi /. 180.0 in
  Frames.earth_rotation_angle jd_ut +. p +. ((Frames.nutation jd_tt).longitude *. Float.cos eps)

let () =
  let fx = Yojson.Safe.from_file "../fixtures/chart/horizons-charts.json" in
  let charts = match field "charts" fx with `List l -> l | _ -> [] in
  let worst = Hashtbl.create 32 in
  let add k v = Hashtbl.replace worst k (Float.max (Float.abs v) (try Hashtbl.find worst k with Not_found -> 0.0)) in
  List.iteri (fun i c ->
    let era = if i < 30 then "1900–2024" else "1800–1899" in
    let jd_ut = num (field "jdUT" c) in
    let lat = num (field "latitude" c) and lon = num (field "longitude" c) in
    let jd = Delta_t.to_tt jd_ut in
    let core = Chart.compute bodies jd jd_ut lat lon 0 ~nutation:true in
    let refs = field "bodies" c in
    Array.iteri (fun k n ->
      match field n refs with
      | `List [ l; b ] ->
        let l = num l and b = num b in
        add (Printf.sprintf "%s %s (″)" n era) (wrap (core.positions.(k).longitude -. (l +. frame_offset jd l b)) *. 3600.0)
      | _ -> ()) names;
    let ut1 = jd_ut < 2437665.5 in
    let key = Printf.sprintf "sidereal time %s (″)" (if ut1 then "UT = UT1 (to 1961)" else "UT = UTC (1962–), incl. DUT1") in
    let theirs = num (field "siderealTime" c) in
    add key (wrap (core.lst -. theirs) *. 3600.0);
    let iau06 = gast06 jd_ut jd +. lon in
    add ("IAU 2006 formula vs Horizons, " ^ key) (wrap (iau06 -. theirs) *. 3600.0);
    add "sidereal time vs IAU 2006 formula (″)" (wrap (core.lst -. iau06) *. 3600.0)) charts;
  print_string "| Quantity | max | main max |\n|---|---:|---:|\n";
  let keys = List.sort compare (Hashtbl.fold (fun k _ a -> k :: a) worst []) in
  List.iter (fun k ->
    let v = Hashtbl.find worst k in
    let m = try List.assoc k main_max with Not_found -> nan in
    Printf.printf "| %s | %.3f | %.3f |\n" k v m;
    match List.assoc_opt k module5 with
    | Some a -> check k (v <= a)
    | None ->
      if String.length k > 13 && String.sub k 0 13 = "sidereal time" then
        (if k <> "sidereal time vs IAU 2006 formula (″)" then
           check k (v <= Hashtbl.find worst ("IAU 2006 formula vs Horizons, " ^ k) +. gmst_bound))
      else if m = m then check k (v <= m)) keys;
  check "sidereal time vs IAU 2006" (Hashtbl.find worst "sidereal time vs IAU 2006 formula (″)" <= gmst_bound);
  (* ---- composition identities ---- *)
  let seed = ref 7 in
  let rand () = seed := (!seed * 1103515245 + 12345) land 0x3fffffff; float_of_int !seed /. float_of_int 0x40000000 in
  let mism = ref 0 and close = ref 0 in
  for _ = 1 to 20000 do
    let jd = 2378496.5 +. (rand () *. 109500.0) in
    let lat = (rand () *. 130.0) -. 65.0 and lon = (rand () *. 360.0) -. 180.0 in
    let core = Chart.compute [| Ephemeris.Sun; Ephemeris.Moon |] jd (Delta_t.to_ut jd) lat lon (int_of_float (rand () *. 7.0)) ~nutation:(rand () < 0.5) in
    let sun = core.positions.(0) in
    (* houses: every longitude in exactly one house, the reported one *)
    let x = rand () *. 360.0 in
    let h = Chart.house_of core.cusps x in
    let inside i = let a = core.cusps.(i) and b = core.cusps.((i + 1) mod 12) in Chart.fwd a x < Chart.fwd a b in
    let count = List.length (List.filter inside (List.init 12 Fun.id)) in
    check "one house" (count = 1 && inside (h - 1));
    (* lots reflect in the ascendant *)
    check "lots" (Float.abs (wrap (core.lots.(0) +. core.lots.(1) -. (2.0 *. core.ascendant))) < 1e-9);
    (* sect vs houses 7–12 (ecliptic rule) for houses-from-the-angles systems below the polar circles *)
    let below = Chart.fwd core.ascendant sun.longitude < 180.0 in
    if Float.abs lat < 60.0 then begin
      let margin = Chart.fwd core.ascendant sun.longitude in
      let near_horizon = Float.min (Float.abs margin) (Float.abs (margin -. 180.0)) < 0.01 || margin > 359.99 in
      if core.day = below then (if near_horizon then incr close else incr mism)
    end
  done;
  Printf.printf "sect vs houses 7–12: %d disagreements away from the horizon, %d within 0.01° of it\n" !mism !close;
  check "sect rule" (!mism = 0);
  if !failures > 0 then (Printf.printf "%d failures\n" !failures; exit 1)
