(* Observation exam against JPL Horizons observer tables for the Greenwich meridian
   (fixtures/horizons/observer_tables.json, TT instants with Horizons' local apparent sidereal
   time):
   1. geometry: our topocentric places at the same TT and Horizons' own sidereal angle, so ΔT and
      UT1/UTC conventions do not enter (Horizons takes UT as UTC after 1962 and extrapolates ΔT
      differently; module 2 examines ΔT against measured data, module 4 sidereal time against
      ERFA);
   2. phase angle, illuminated fraction and angular diameter. *)
open Celestine

let failures = ref 0
let check name ok = if not ok then (incr failures; Printf.printf "FAIL %s\n" name)
let wrap x = x -. (360.0 *. Float.round (x /. 360.0))

let () =
  let ic = open_in "../fixtures/horizons/observer_tables.json" in
  let body = ref "" and rows = Hashtbl.create 4 in
  (try
     while true do
       let l = String.trim (input_line ic) in
       if String.length l > 3 && l.[0] = '"' && String.ends_with ~suffix:": [" l then
         body := String.sub l 1 (String.index_from l 1 '"' - 1)
       else if String.length l > 2 && l.[0] = '[' && l.[1] <> '"' && !body <> "" then begin
         let f = List.map (fun x -> float_of_string (String.trim x))
             (String.split_on_char ',' (String.sub l 1 (String.index l ']' - 1))) in
         Hashtbl.replace rows !body (Array.of_list f :: Option.value (Hashtbl.find_opt rows !body) ~default:[])
       end
     done
   with End_of_file -> close_in ic);
  let ob = { Observe.latitude = 51.4769; longitude = 0.0; elevation = 46.0 } in
  let deg = Float.pi /. 180.0 in
  let errors (p : Observe.place) r =
    [| wrap (p.right_ascension -. r.(1)) *. 3600.0 *. cos (r.(2) *. deg); (p.declination -. r.(2)) *. 3600.0;
       wrap (p.azimuth -. r.(3)) *. 3600.0 *. cos (r.(4) *. deg); (p.altitude -. r.(4)) *. 3600.0 |] in
  print_string "| Body | RA·cos δ ″ | Dec ″ | Az·cos h ″ | Alt ″ | phase ° | illum. % | diameter ″ |\n|---|---:|---:|---:|---:|---:|---:|---:|\n";
  List.iter (fun (name, b, lim) ->
    let rs = Option.value (Hashtbl.find_opt rows name) ~default:[] in
    let w = Array.make 9 0.0 in
    let upd i x = w.(i) <- Float.max w.(i) (Float.abs x) in
    List.iter (fun r ->
      let tt = r.(0) in
      (* 1. geometry with Horizons' Earth rotation *)
      let s = Observe.site_with ~tt ~theta:(r.(5) *. 15.0 *. deg) ob in
      Array.iteri upd (errors (Observe.place s (Observe.apparent s b)) r);
      (* 2. phase and disks *)
      let ut = Delta_t.to_ut tt in
      if name <> "Sun" then begin
        let ph = Observe.phase ~observer:ob b ut in
        upd 6 (ph.phase_angle -. r.(8));
        upd 7 ((ph.illumination *. 100.0) -. r.(6))
      end;
      upd 8 ((2.0 *. Observe.disk_radius ~observer:ob b ut *. 3600.0) -. r.(7))) rs;
    Printf.printf "| %s | %.3f | %.3f | %.3f | %.3f | %.4f | %.4f | %.3f |\n" name
      w.(0) w.(1) w.(2) w.(3) w.(6) w.(7) w.(8);
    check (name ^ " rows") (List.length rs = 60);
    check (name ^ " geometry") (Array.for_all (fun x -> x < lim) (Array.sub w 0 4));
    check (name ^ " phase") (w.(6) < 0.02 && w.(7) < 0.02);
    check (name ^ " diameter") (w.(8) < 0.5))
    [ ("Sun", Ephemeris.Sun, 0.5); ("Moon", Ephemeris.Moon, 4.0); ("Mars", Ephemeris.Mars, 1.5); ("Jupiter", Ephemeris.Jupiter, 1.5) ];
  if !failures > 0 then exit 1
