(* Module 12 exam (progressions). Progressions compose module 5–11 results (each examined against
   JPL Horizons) through an affine time map; the exam checks the composition:
   - the tropical year and month derived from module 4's arguments against Simon et al. (1994)
     (IERS Conventions 2010, Table 5.2: L☉ and L☾ mean-longitude rates);
   - each progressed event, at its real time t, is the event of the sky at p(t): sign ingresses on
     the boundary, stations at a zero of the rate, lunation phases at their elongation, aspect hits
     at ±φ from the natal longitude;
   - the lifted arc against a dense unwrapped sampling of the longitude;
   - directed aspect hits and ingresses: natal + solar arc at the event equals the level;
   - progressed state = positions at p(t), solar arc = λ☉(p) − λ☉(b). *)
open Celestine

let failures = ref 0
let check name ok = if not ok then (incr failures; Printf.printf "FAIL %s\n" name)
let wrap x = x -. (360.0 *. Float.round (x /. 360.0))

let () =
  print_string "| Quantity | value | bound |\n|---|---:|---:|\n";
  (* Simon et al. 1994 / IERS 2010 Table 5.2: F + Ω − D and F + Ω rates, arcsec per century *)
  let iers_sun = 1739527262.8478 -. 6962890.5431 -. 1602961601.2090 and iers_moon = 1739527262.8478 -. 6962890.5431 in
  let y_iers = 1296000.0 *. 36525.0 /. iers_sun and m_iers = 1296000.0 *. 36525.0 /. iers_moon in
  Printf.printf "| tropical year (days) | %.9f | IERS %.9f |\n" Progressions.year_days y_iers;
  Printf.printf "| tropical month (days) | %.9f | IERS %.9f |\n" Progressions.month_days m_iers;
  check "year" (Float.abs (Progressions.year_days -. y_iers) < 1e-5);
  check "month" (Float.abs (Progressions.month_days -. m_iers) < 1e-6);
  let seed = ref 5 in
  let rand () = seed := (!seed * 1103515245 + 12345) land 0x3fffffff; float_of_int !seed /. float_of_int 0x40000000 in
  let bodies = Ephemeris.[| Sun; Moon; Mercury; Venus; Mars; Jupiter; Saturn; Uranus; Neptune; Pluto |] in
  let worst = Hashtbl.create 8 in
  let add k v = Hashtbl.replace worst k (Float.max (Float.abs v) (try Hashtbl.find worst k with Not_found -> 0.0)) in
  for trial = 0 to 7 do
    let kind = trial mod 3 in
    let b = 2415020.5 +. (rand () *. 36000.0) in
    let k = Progressions.rate kind in
    let t0 = b +. (rand () *. 3650.0) in
    let t1 = t0 +. (if kind = 1 then 1500.0 else 7300.0) in
    let p t = Progressions.prog b k t in
    Array.iter (fun body ->
      let ev = Progressions.ingresses body b kind t0 t1 ~nutation:false in
      Array.iteri (fun e t ->
        let q = Ephemeris.position body (p t) in
        add "ingress: off the boundary at p(t) (progressed days)"
          (wrap (q.longitude -. (30.0 *. float_of_int ev.targets.(e))) /. q.longitude_speed)) ev.times;
      (match body with
       | Ephemeris.Sun | Moon -> ()
       | _ ->
         let st = Progressions.stations body b kind t0 t1 ~nutation:false in
         Array.iter (fun t ->
           let q = Ephemeris.position body (p t) in
           (* a station: the rate changes sign within tol of p(t) *)
           let a = Ephemeris.position body (p t -. 1e-5) and z = Ephemeris.position body (p t +. 1e-5) in
           add "station: rate sign change around p(t) (count of failures)"
             (if (a.longitude_speed < 0.0) <> (z.longitude_speed < 0.0) then 0.0 else 1.0);
           ignore q) st.times);
      (* aspect passes to random natal points *)
      let pts = Array.init 5 (fun _ -> rand () *. 360.0) and an = [| 0.0; 90.0; 120.0 |] in
      let ps = Progressions.passes body b kind pts an (Array.make 15 1.0) t0 t1 ~nutation:false in
      Array.iter (fun (ps : Transits.pass) ->
        Array.iter (fun t ->
          let q = Ephemeris.position body (p t) in
          let d = Float.abs (Numerics.signed_deg (q.longitude -. pts.(ps.point))) in
          add "aspect hit: |sep − φ| at p(t) / rate (progressed days)" ((d -. an.(ps.aspect)) /. q.longitude_speed)) ps.exact) ps) bodies;
    let lp = Progressions.lunar_phases b kind t0 t1 [| 0.0; 45.0; 90.0; 135.0; 180.0; 225.0; 270.0; 315.0 |] ~nutation:false in
    Array.iteri (fun e t ->
      let s = Ephemeris.position Ephemeris.Sun (p t) and m = Ephemeris.position Ephemeris.Moon (p t) in
      add "lunation phase: elongation at p(t) / rate (progressed days)"
        (wrap (m.longitude -. s.longitude -. (45.0 *. float_of_int lp.targets.(e))) /. (m.longitude_speed -. s.longitude_speed))) lp.times;
    (* lifted arc vs dense unwrapping *)
    Array.iter (fun body ->
      let t = t1 in
      let lb = (Ephemeris.position body b).longitude and lq = (Ephemeris.position body (p t)).longitude in
      let a = Progressions.arc body lb lq b (p t) ~nutation:false in
      let n = 4000 in
      let acc = ref 0.0 and prev = ref lb in
      for i = 1 to n do
        let x = (Ephemeris.position body (b +. ((p t -. b) *. float_of_int i /. float_of_int n))).longitude in
        acc := !acc +. Numerics.signed_deg (x -. !prev); prev := x
      done;
      add "lifted arc vs dense unwrapping (°)" (a -. !acc)) bodies;
    (* state: positions at p(t), solar arc *)
    let t = t1 in
    let st = Progressions.state bodies b t kind 100.0 23.44 45.0 2 ~nutation:false in
    Array.iteri (fun i body -> add "state position vs ephemeris at p(t) (°)" (wrap (st.positions.(i).longitude -. (Ephemeris.position body (p t)).longitude))) bodies;
    let ps = Progressions.prog b Progressions.year_days t in
    add "solar arc vs λ☉(p) − λ☉(b) (°)" (wrap (st.solar_arc -. ((Ephemeris.position Ephemeris.Sun ps).longitude -. (Ephemeris.position Ephemeris.Sun b).longitude)));
    (* directions *)
    let natal = Array.init 6 (fun _ -> rand () *. 360.0) and pts = Array.init 4 (fun _ -> rand () *. 360.0) and an = [| 0.0; 60.0; 90.0; 180.0 |] in
    let sb = (Ephemeris.position Ephemeris.Sun b).longitude in
    let arc t = let q = Progressions.prog b Progressions.year_days t in
      Progressions.arc Ephemeris.Sun sb (Ephemeris.position Ephemeris.Sun q).longitude b q ~nutation:false in
    let dp = Progressions.directed_passes b natal pts an (Array.make (6 * 4 * 4) 1.0) t0 t1 ~nutation:false in
    Array.iter (fun (d : Transits.pass) ->
      let x = natal.(d.point / 4) and l = pts.(d.point mod 4) in
      Array.iter (fun t -> add "directed hit: |sep − φ| (°)" (Float.abs (Numerics.signed_deg (x +. arc t -. l)) -. an.(d.aspect))) d.exact) dp;
    let di = Progressions.directed_ingresses b natal t0 t1 ~nutation:false in
    Array.iter (fun r ->
      let x = natal.(int_of_float r.(1)) and s = int_of_float r.(2) and dir = r.(3) in
      let boundary = 30.0 *. float_of_int (if dir > 0.0 then s else (s + 1) mod 12) in
      add "directed ingress: off the boundary (°)" (wrap (x +. arc r.(0) -. boundary))) di
  done;
  let bound = [
    ("ingress: off the boundary at p(t) (progressed days)", 2e-6);
    ("station: rate sign change around p(t) (count of failures)", 0.0);
    ("aspect hit: |sep − φ| at p(t) / rate (progressed days)", 2e-6);
    ("lunation phase: elongation at p(t) / rate (progressed days)", 2e-6);
    ("lifted arc vs dense unwrapping (°)", 1e-9);
    ("state position vs ephemeris at p(t) (°)", 1e-12);
    ("solar arc vs λ☉(p) − λ☉(b) (°)", 1e-9);
    ("directed hit: |sep − φ| (°)", 1e-5);
    ("directed ingress: off the boundary (°)", 1e-5);
  ] in
  List.iter (fun (k, lim) ->
    let v = try Hashtbl.find worst k with Not_found -> nan in
    Printf.printf "| %s | %.2e | %.0e |\n" k v lim;
    check k (v <= lim)) bound;
  if !failures > 0 then (Printf.printf "%d failures\n" !failures; exit 1)
