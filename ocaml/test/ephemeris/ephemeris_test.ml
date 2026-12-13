(* Module 5 exam: apparent geocentric positions (mean ecliptic and equinox of date) against JPL
   Horizons, the same fixtures and columns main's precision gate uses (budgets.json precision);
   speed and retrograde against a central difference of our own longitudes. *)
open Celestine

let failures = ref 0
let check name ok = if not ok then (incr failures; Printf.printf "FAIL %s\n" name)

(* rows of a fixture: (jd_tt, lon, lat, dist) from lines "[jd, "iso", lon, lat, dist, ...]," *)
let rows file =
  let ic = open_in ("../fixtures/horizons/" ^ file) in
  let out = ref [] in
  (try
     while true do
       let l = String.trim (input_line ic) in
       if String.length l > 2 && l.[0] = '[' && l.[1] <> '"' then begin
         let l = String.sub l 1 (String.length l - 1) in
         let l = match String.index_opt l ']' with Some j -> String.sub l 0 j | None -> l in
         match String.split_on_char ',' l with
         | jd :: _iso :: lon :: lat :: dist :: _ ->
             out := (float_of_string (String.trim jd), float_of_string (String.trim lon),
                     float_of_string (String.trim lat), float_of_string (String.trim dist)) :: !out
         | _ -> ()
       end
     done
   with End_of_file -> close_in ic);
  List.rev !out

let wrap x = x -. (360.0 *. Float.round (x /. 360.0))

(* The fixtures' "mean ecliptic of date" is IAU 1976 precession (Lieske ζ, θ, z) and IAU 1980
   obliquity (README); ours is the precession derived from the oracle (module 4, ≈ IAU 2006),
   whose rate differs by ≈ 0.3″/cy. Undo the fixture's documented rotation back to ICRF and apply
   ours (Frames_data Fukushima–Williams angles), so the exam measures positions, not conventions. *)
let to_our_frame jd lon lat =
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
  let v = (cos b *. cos l, cos b *. sin l, sin b) in
  (* fixture: e = R1(ε) R3(−z) R2(θ) R3(−ζ) x  ⇒  x = R3(ζ) R2(−θ) R3(z) R1(−ε) e *)
  let x = r3 zeta (r2 (-.theta) (r3 z (r1 (-.eps) v))) in
  let horner c = Array.fold_right (fun a acc -> a +. (t *. acc)) c 0.0 in
  let g = horner Celestine.Frames_data.fw_gamma *. as_ and ph = horner Celestine.Frames_data.fw_phi *. as_
  and ps = horner Celestine.Frames_data.fw_psi *. as_ in
  let (x, y, z) = r3 (-.ps) (r1 ph (r3 g x)) in
  (Float.atan2 y x /. d2r, Float.atan2 z (Float.sqrt ((x *. x) +. (y *. y))) /. d2r)

(* main's budgets (budgets.json precision, arcsec) for comparison *)
let bodies =
  [ ("sun.json", Ephemeris.Sun, 0.33, 0.16); ("moon.json", Ephemeris.Moon, 8.0, 1.4); ("mercury.json", Ephemeris.Mercury, 1.21, 0.76);
    ("venus.json", Ephemeris.Venus, 0.61, 0.47); ("mars.json", Ephemeris.Mars, 1.24, 0.72);
    ("jupiter.json", Ephemeris.Jupiter, 1.43, 0.67); ("saturn.json", Ephemeris.Saturn, 1.8, 1.1);
    ("uranus.json", Ephemeris.Uranus, 3.6, 0.7); ("neptune.json", Ephemeris.Neptune, 4.9, 0.38);
    ("pluto.json", Ephemeris.Pluto, 3.4, 0.37); ("chiron.json", Ephemeris.Chiron, 21000.0, 2400.0) ]

let () =
  print_string "| Body | samples | lon max ″ | lat max ″ | main budget lon/lat ″ | dist max (rel) |\n|---|---:|---:|---:|---:|---:|\n";
  List.iter
    (fun (file, b, blon, blat) ->
      let rs = rows file in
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
      check (file ^ " longitude beats main") (!ml < blon);
      check (file ^ " latitude beats main") (!mb < blat))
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
      jd := !jd +. 1.7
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
      let a = Ephemeris.apparent fr d !jd e ~speed:false ~nutation:false in
      worst := Float.max !worst (Float.max (Float.abs (wrap (a.longitude -. lon))) (Float.abs (a.latitude -. lat)) *. 3600.0);
      jd := !jd +. 3.1
    done) [ Ephemeris.Mercury; Ephemeris.Venus; Ephemeris.Mars; Ephemeris.Jupiter; Ephemeris.Pluto ];
  Printf.printf "light-time step vs exact fixed point: max %.2e″\n" !worst;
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
    let a = Ephemeris.moon_apparent fr !jd ~speed:false ~nutation:false in
    worst := Float.max !worst (Float.max (Float.abs (wrap (a.longitude -. lon))) (Float.abs (a.latitude -. lat)) *. 3600.0);
    jd := !jd +. 0.9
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
      jd := !jd +. 1.3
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
    let (n, _, a, _) = Ephemeris.true_points (Ephemeris.date_frame t) t e in
    dn := Float.max !dn (Float.abs (wrap (n -. (Ephemeris.true_node_of !jd).north_node)) *. 3600.0);
    da := Float.max !da (Float.abs (wrap (a -. (Ephemeris.true_lilith_of !jd).a_longitude)) *. 3600.0);
    jd := !jd +. 2.3
  done;
  Printf.printf "true points: series vs state-based osculating, 1000–3000: node max %.1f″, apogee max %.1f″\n" !dn !da;
  (* the nutation series carried in the ephemeris data against module 4's, and its analytic rate *)
  let dv = ref 0.0 and dr = ref 0.0 in
  let jd = ref 2086310.5 in
  while !jd < 2816790.0 do
    let v, r = Ephemeris.nutation_lon !jd in
    dv := Float.max !dv (Float.abs (v -. (Frames.nutation !jd).longitude) *. 3600.0);
    let a, _ = Ephemeris.nutation_lon (!jd -. 0.01) and c, _ = Ephemeris.nutation_lon (!jd +. 0.01) in
    dr := Float.max !dr (Float.abs (r -. ((c -. a) /. 0.02)));
    jd := !jd +. 7.3
  done;
  Printf.printf "nutation in longitude vs module 4: max %.2e″; rate vs difference %.2e °/day\n" !dv !dr;
  check "nutation series" (!dv < 1e-5);
  check "nutation rate" (!dr < 1e-9);
  check "light-time step" (!worst < 1e-3);
  if !failures > 0 then exit 1
