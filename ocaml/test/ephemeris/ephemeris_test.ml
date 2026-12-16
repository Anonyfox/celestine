(* Module 5 exam: apparent geocentric positions (mean ecliptic and equinox of date) against JPL
   Horizons, the same fixtures and columns main's precision gate uses (budgets.json precision);
   speed and retrograde against a central difference of our own longitudes. *)
open Celestine
open Celestine_test_support


(* a Horizons fixture: its rows (jd_tt, lon, lat, dist) and the independent quantity-31 frame check *)
let fixture file =
  let j = Yojson.Safe.from_file ("../fixtures/horizons/" ^ file) in
  let open Yojson.Safe.Util in
  let num v = match v with `Int i -> float_of_int i | v -> to_number v in
  let rows =
    j |> member "rows" |> to_list
    |> List.map (fun r ->
           match to_list r with
           | jd :: _iso :: lon :: lat :: dist :: _ -> (num jd, num lon, num lat, num dist)
           | _ -> failwith ("malformed row in " ^ file))
  in
  (rows, num (member "crosscheck_max_arcsec" j))

let rows file = fst (fixture file)

(* sampling density of the domain-wide certificates: full with CELESTINE_EXAM=full (dune build
   @exam), a tenth otherwise (dune test); the factor is not a ratio of small integers, so the coarse
   sweep still lands on every phase of the synodic cycles *)
let stride = match Sys.getenv_opt "CELESTINE_EXAM" with Some "full" -> 1.0 | _ -> 10.37

(* The fixtures' "mean ecliptic of date" is IAU 1976 precession (Lieske ζ, θ, z) and IAU 1980
   obliquity (README); ours is the precession derived from the oracle (module 4, ≈ IAU 2006),
   whose rate differs by ≈ 0.3″/cy. Undo the fixture's documented rotation back to ICRF and apply
   ours (Frames_data Fukushima–Williams angles), so the exam measures positions, not conventions. *)
(* The state-based osculating points (exact rate identities ḣ = r × a, ė = (a × h + v × ḣ)/μ with the
   Sun's tidal acceleration on the Earth–Moon pair, [Spec.Moon.momentum_rate],
   [eccentricity_rate]): an independent construction the shipped series are checked against. *)
(** True (osculating) ascending node and apogee of the Moon's geometric geocentric orbit, with
    exact rates: h = r × v, e = (v × h)/μ − r̂, ḣ = r × a, ė = (a × h + v × ḣ)/μ, a the Sun's tidal
    acceleration on the Earth–Moon pair ([Spec.Moon.momentum_rate], [eccentricity_rate]). Built in
    the inertial J2000 frame; h, e and their rates are then rotated into the frame of date
    (M x, M ẋ + Ṁ x), so no velocity of the rotating axes enters. Returns (node °, node °/day,
    apogee °, apogee °/day). *)
let true_points (m, md) t (e : float array) =
  let open Ephemeris in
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


(* the precision gate (budgets.json precision, AGENTS.md): per body, worst longitude and latitude
   error in arcsec and the minimum number of fixture rows *)
let bodies =
  let j = Yojson.Safe.from_file "../../../budgets.json" in
  let open Yojson.Safe.Util in
  let num v = match v with `Int i -> float_of_int i | v -> to_number v in
  j |> member "precision" |> to_assoc
  |> List.map (fun (name, l) ->
         let body =
           match Array.find_index (( = ) name) Ephemeris.body_names with
           | Some i -> Ephemeris.bodies.(i)
           | None -> failwith ("budgets.json precision: unknown body " ^ name)
         in
         ( String.lowercase_ascii name ^ ".json", body, num (member "lonArcsec" l),
           num (member "latArcsec" l), to_int (member "minSamples" l) ))

let () =
  print_string "| Body | samples | lon max ″ | lat max ″ | budget lon/lat ″ | dist max (rel) |\n|---|---:|---:|---:|---:|---:|\n";
  List.iter
    (fun (file, b, blon, blat, min_samples) ->
      let rs, crosscheck = fixture file in
      check (file ^ " has at least minSamples rows") (List.length rs >= min_samples);
      check (file ^ " quantity-31 frame check") (crosscheck < 0.5);
      let ml = ref 0.0 and mb = ref 0.0 and md = ref 0.0 in
      List.iter (fun (jd, lon, lat, dist) ->
        let lon, lat = to_our_frame jd lon lat in
        let p = Ephemeris.position ~speed:false b jd in
        if Sys.getenv_opt "EPH_DUMP" = Some file then
          Printf.printf "  %.1f %.3f %.3f\n" ((jd -. 2451545.0) /. 365.25 +. 2000.0)
            (wrap (p.longitude -. lon) *. 3600.0) ((p.latitude -. lat) *. 3600.0);
        ml := Float.max !ml (Float.abs (wrap (p.longitude -. lon)) *. 3600.0);
        mb := Float.max !mb (Float.abs (p.latitude -. lat) *. 3600.0);
        md := Float.max !md (Float.abs (p.distance -. dist) /. dist)) rs;
      Printf.printf "| %s | %d | %.3f | %.3f | %.2f / %.2f | %.1e |\n" file (List.length rs) !ml !mb blon blat !md;
      check (file ^ " longitude within budget") (!ml < blon);
      check (file ^ " latitude within budget") (!mb < blat))
    bodies;
  (* speed and retrograde flag vs a central difference of our own longitudes, every 1.7 days over
     1000–3000; flag mismatches only allowed where |speed| is below the difference's own error *)
  List.iter (fun b ->
    let worst = ref 0.0 and flips = ref 0 and n = ref 0 in
    let jd = ref 2086310.5 in
    while !jd < 2816790.0 do
      let p = Ephemeris.position b !jd in
      let h = 0.01 in
      let a = Ephemeris.position ~speed:false b (!jd -. h) and c = Ephemeris.position ~speed:false b (!jd +. h) in
      let fd = wrap (c.longitude -. a.longitude) /. (2.0 *. h) in
      worst := Float.max !worst (Float.abs (fd -. p.longitude_speed));
      if (fd < 0.0) <> p.is_retrograde && Float.abs fd > 1e-6 then incr flips;
      incr n;
      jd := !jd +. (1.7 *. stride)
    done;
    Printf.printf "speed check: max |analytic − difference| %.2e °/day, retrograde mismatches %d of %d\n" !worst !flips !n;
    check "speed" (!worst < 1e-5);
    check "retrograde" (!flips = 0))
    [ Ephemeris.Mercury; Ephemeris.Venus; Ephemeris.Mars; Ephemeris.Saturn; Ephemeris.Sun; Ephemeris.Moon ];
  (* light-time certificate ([Spec.Ephemeris] module doc): the shipped second-order step against
     the exact fixed point τ = |P(t − τ) − E(t)|/c iterated to convergence on the ephemeris itself,
     with the same aberration; every 3.1 days over 1000–3000 *)
  let worst = ref 0.0 in
  List.iter (fun b ->
    let d = Ephemeris.data b in
    let jd = ref 2086310.5 in
    while !jd < 2816790.0 do
      let t = (!jd -. 2451545.0) /. 36525.0 in
      let e = Array.make 6 0.0 and p = Array.make 6 0.0 in
      let fr = Ephemeris.date_frame t in
      let (m, _) = fr in
      Ephemeris.earth_state t e;
      let tau = ref 0.0 in
      for _ = 1 to 6 do
        Ephemeris_eval.state d (t -. (!tau /. 36525.0)) p;
        let gx = p.(0) -. e.(0) and gy = p.(1) -. e.(1) and gz = p.(2) -. e.(2) in
        tau := Float.sqrt ((gx *. gx) +. (gy *. gy) +. (gz *. gz)) /. Ephemeris.c_au_day
      done;
      Ephemeris_eval.state d (t -. (!tau /. 36525.0)) p;
      let gx = p.(0) -. e.(0) and gy = p.(1) -. e.(1) and gz = p.(2) -. e.(2) in
      let k = Float.sqrt ((gx *. gx) +. (gy *. gy) +. (gz *. gz)) /. Ephemeris.c_au_day in
      let x0 = gx +. (k *. e.(3)) and y0 = gy +. (k *. e.(4)) and z0 = gz +. (k *. e.(5)) in
      let x = (m.(0) *. x0) +. (m.(1) *. y0) +. (m.(2) *. z0) and y = (m.(3) *. x0) +. (m.(4) *. y0) +. (m.(5) *. z0)
      and z = (m.(6) *. x0) +. (m.(7) *. y0) +. (m.(8) *. z0) in
      let lon = Float.atan2 y x *. 180.0 /. Float.pi and lat = Float.atan2 z (Float.sqrt ((x *. x) +. (y *. y))) *. 180.0 /. Float.pi in
      let a = Ephemeris.apparent fr d !jd e ~speed:false Ephemeris.no_nutation in
      worst := Float.max !worst (Float.max (Float.abs (wrap (a.longitude -. lon))) (Float.abs (a.latitude -. lat)) *. 3600.0);
      jd := !jd +. (3.1 *. stride)
    done) [ Ephemeris.Mercury; Ephemeris.Venus; Ephemeris.Mars; Ephemeris.Jupiter; Ephemeris.Pluto ];
  Printf.printf "light-time step vs exact fixed point: max %.2e″\n" !worst;
  check "light-time step" (!worst < 1e-3);
  (* the Moon's apparent place G − τĠ ([Spec.Moon]) against the exact construction: the Moon at
     t − τ (fixed point) seen from Earth at t, plus annual aberration; every 0.9 days over 1000–3000 *)
  let worst = ref 0.0 in
  let jd = ref 2086310.5 in
  while !jd < 2816790.0 do
    let t = (!jd -. 2451545.0) /. 36525.0 in
    let fr = Ephemeris.date_frame t in
    let (m, _) = fr in
    let e = Array.make 6 0.0 and e2 = Array.make 6 0.0 and g = Array.make 6 0.0 in
    Ephemeris.earth_state t e;
    let tau = ref 0.0 and x = ref 0.0 and y = ref 0.0 and z = ref 0.0 in
    for _ = 1 to 5 do
      let tt = t -. (!tau /. 36525.0) in
      Ephemeris_eval.state Ephemeris_data.moon tt g;
      Ephemeris.earth_state tt e2;
      x := g.(0) +. e2.(0) -. e.(0); y := g.(1) +. e2.(1) -. e.(1); z := g.(2) +. e2.(2) -. e.(2);
      tau := Float.sqrt ((!x *. !x) +. (!y *. !y) +. (!z *. !z)) /. Ephemeris.c_au_day
    done;
    let x0 = !x +. (!tau *. e.(3)) and y0 = !y +. (!tau *. e.(4)) and z0 = !z +. (!tau *. e.(5)) in
    let rx = (m.(0) *. x0) +. (m.(1) *. y0) +. (m.(2) *. z0) and ry = (m.(3) *. x0) +. (m.(4) *. y0) +. (m.(5) *. z0)
    and rz = (m.(6) *. x0) +. (m.(7) *. y0) +. (m.(8) *. z0) in
    let lon = Float.atan2 ry rx *. 180.0 /. Float.pi and lat = Float.atan2 rz (Float.sqrt ((rx *. rx) +. (ry *. ry))) *. 180.0 /. Float.pi in
    let a = Ephemeris.moon_apparent fr !jd ~speed:false Ephemeris.no_nutation in
    worst := Float.max !worst (Float.max (Float.abs (wrap (a.longitude -. lon))) (Float.abs (a.latitude -. lat)) *. 3600.0);
    jd := !jd +. (0.9 *. stride)
  done;
  Printf.printf "Moon apparent G − τĠ vs exact light time + aberration: max %.2e″\n" !worst;
  check "moon apparent" (!worst < 1e-3);
  (* lunar points: the analytic rates (ḣ = r × a, ė = (a × h + v × ḣ)/μ with the Sun's tidal
     acceleration) against a central difference of the longitudes themselves, every 1.3 days *)
  List.iter (fun (name, b, tol) ->
    let worst = ref 0.0 and jd = ref 2086310.5 in
    while !jd < 2816790.0 do
      let p = Ephemeris.position b !jd in
      let a = Ephemeris.position ~speed:false b (!jd -. 0.01) and c = Ephemeris.position ~speed:false b (!jd +. 0.01) in
      worst := Float.max !worst (Float.abs ((wrap (c.longitude -. a.longitude) /. 0.02) -. p.longitude_speed));
      jd := !jd +. (1.3 *. stride)
    done;
    Printf.printf "%s: max |analytic rate − difference| %.2e °/day\n" name !worst;
    check (name ^ " rate") (!worst < tol))
    [ ("mean node", Ephemeris.NorthNode, 1e-6); ("mean Lilith", Ephemeris.Lilith, 1e-6) ];
  (* true node and true Lilith against JPL Horizons' osculating geocentric elements (J2000
     ecliptic): node Ω and the perigee direction from (Ω, i, ω), apogee opposite *)
  let nums = ref [] in
  let ic = open_in "../fixtures/horizons/moon_elements.json" in
  (try
     while true do
       let l = String.trim (input_line ic) in
       if String.length l > 2 && l.[0] = '[' && l.[1] <> '"' then
         match String.split_on_char ',' (String.sub l 1 (String.index l ']' - 1)) with
         | jd :: _iso :: _ec :: inc :: om :: w :: _ ->
             let f x = float_of_string (String.trim x) in
             nums := (f jd, f inc, f om, f w) :: !nums
         | _ -> ()
     done
   with End_of_file -> close_in ic);
  (* Horizons' J2000 elements into the mean ecliptic and equinox of date (the rewrite's frame):
     the orbit normal k and the perigee direction rotated by module 4's precession *)
  let d2r = Float.pi /. 180.0 in
  let rotate (m, _) (x, y, z) =
    ((m.(0) *. x) +. (m.(1) *. y) +. (m.(2) *. z), (m.(3) *. x) +. (m.(4) *. y) +. (m.(5) *. z)) in
  let horizons_points jd inc om w =
    let fr = Ephemeris.date_frame ((jd -. 2451545.0) /. 36525.0) in
    let i = inc *. d2r and o = om *. d2r and w = w *. d2r in
    let kx, ky = rotate fr (sin i *. sin o, -.sin i *. cos o, cos i) in
    let px, py = rotate fr ((cos o *. cos w) -. (sin o *. sin w *. cos i), (sin o *. cos w) +. (cos o *. sin w *. cos i), sin w *. sin i) in
    (Float.atan2 kx (-.ky) /. d2r, Float.atan2 (-.py) (-.px) /. d2r) in
  let wn = ref 0.0 and wa = ref 0.0 in
  List.iter (fun (jd, inc, om, w) ->
    let hn, ha = horizons_points jd inc om w in
    let n = Ephemeris.true_node_of jd and a = Ephemeris.true_lilith_of jd in
    wn := Float.max !wn (Float.abs (wrap (n.north_node -. hn)) *. 3600.0);
    wa := Float.max !wa (Float.abs (wrap (a.a_longitude -. ha)) *. 3600.0)) !nums;
  Printf.printf "true node vs Horizons osculating (%d rows): max %.1f″; true Lilith (apogee): max %.1f″\n"
    (List.length !nums) !wn !wa;
  check "true node vs Horizons" (List.length !nums > 150 && !wn < 60.0);
  (* main's true node is off by up to 1427″ and its true Lilith by up to 29° (vs ours, 1900–2100) *)
  check "true Lilith vs Horizons" (!wa < 1200.0);
  (* rates against Horizons' osculating rates: central differences of its elements at t ± 6 h *)
  let trip = ref [] in
  let ic = open_in "../fixtures/horizons/moon_element_rates.json" in
  (try
     while true do
       let l = String.trim (input_line ic) in
       if String.length l > 2 && l.[0] = '[' && l.[1] <> '"' then
         match String.split_on_char ',' (String.sub l 1 (String.index l ']' - 1)) with
         | jd :: _iso :: _ec :: inc :: om :: w :: _ ->
             let f x = float_of_string (String.trim x) in
             trip := (f jd, f inc, f om, f w) :: !trip
         | _ -> ()
     done
   with End_of_file -> close_in ic);
  let trip = Array.of_list (List.rev !trip) in
  let rn = ref 0.0 and ra = ref 0.0 and sn = ref 0.0 and sa = ref 0.0 in
  for k = 0 to (Array.length trip / 3) - 1 do
    let pa = trip.(3 * k) and pb = trip.((3 * k) + 1) and pc = trip.((3 * k) + 2) in
    let hp (jd, inc, om, w) = horizons_points jd inc om w in
    let (na, aa) = hp pa and (nc, ac) = hp pc in
    let hn = wrap (nc -. na) /. 0.5 and ha = wrap (ac -. aa) /. 0.5 in
    let (jd, _, _, _) = pb in
    let n = Ephemeris.true_node_of jd and a = Ephemeris.true_lilith_of jd in
    rn := Float.max !rn (Float.abs (n.n_speed -. hn)); ra := Float.max !ra (Float.abs (a.a_speed -. ha));
    sn := Float.max !sn (Float.abs hn); sa := Float.max !sa (Float.abs ha)
  done;
  Printf.printf "true node rate vs Horizons (%d epochs): max %.2e °/day (rates up to %.2f); true Lilith rate: max %.2e °/day (up to %.2f)\n"
    (Array.length trip / 3) !rn !sn !ra !sa;
  (* main's true-node speed is off by up to 0.17 °/day and its true-Lilith speed by up to 6 °/day
     (its series vs ours, 1900–2100) *)
  check "true node rate vs Horizons" (Array.length trip = 120 && !rn < 5e-3);
  check "true Lilith rate vs Horizons" (!ra < 0.1);
  (* the series against the independent state-based osculating points (Moon series + exact rate
     identities), every 2.3 days over 1000–3000 *)
  let dn = ref 0.0 and da = ref 0.0 in
  let jd = ref 2086310.5 in
  while !jd < 2816790.0 do
    let t = (!jd -. 2451545.0) /. 36525.0 in
    let e = Array.make 6 0.0 in
    Ephemeris.earth_state t e;
    let (n, _, a, _) = true_points (Ephemeris.date_frame t) t e in
    dn := Float.max !dn (Float.abs (wrap (n -. (Ephemeris.true_node_of !jd).north_node)) *. 3600.0);
    da := Float.max !da (Float.abs (wrap (a -. (Ephemeris.true_lilith_of !jd).a_longitude)) *. 3600.0);
    jd := !jd +. (2.3 *. stride)
  done;
  Printf.printf "true points: series vs state-based osculating, 1000–3000: node max %.1f″, apogee max %.1f″\n" !dn !da;
  (* the series' truncation (docs/ephemeris.md: terms kept for speed against main) *)
  check "true node series vs osculating" (!dn < 125.0);
  check "true apogee series vs osculating" (!da < 1800.0);
  (* the nutation series carried in the ephemeris data against module 4's, and its analytic rate *)
  let dv = ref 0.0 and dr = ref 0.0 in
  let jd = ref 2086310.5 in
  while !jd < 2816790.0 do
    let v, r = Ephemeris.nutation_lon !jd in
    dv := Float.max !dv (Float.abs (v -. (Frames.nutation !jd).longitude) *. 3600.0);
    let a, _ = Ephemeris.nutation_lon (!jd -. 0.01) and c, _ = Ephemeris.nutation_lon (!jd +. 0.01) in
    dr := Float.max !dr (Float.abs (r -. ((c -. a) /. 0.02)));
    jd := !jd +. (7.3 *. stride)
  done;
  Printf.printf "nutation in longitude vs module 4: max %.2e″; rate vs difference %.2e °/day\n" !dv !dr;
  check "nutation series" (!dv < 1e-5);
  check "nutation rate" (!dr < 1e-9);
  if !failures > 0 then exit 1
