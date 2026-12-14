(* Small-body exam: the shipped series of Chiron, Ceres, Pallas, Juno and Vesta against JPL
   Horizons (fixtures/dynamics: barycentric ICRF geometric positions every 137 days, JPL
   small-body solutions), as geometric geocentric directions (body − Earth, both shipped) over
   the modelled span 1800–2200, main's `celestine/precise` span. Main's precise Chebyshev model
   (scripts/chiron/ASTEROIDS.md on main, 2026-10) reached a model max of Chiron 0.70″, Ceres
   0.83″, Pallas 0.77″, Juno 0.81″, Vesta 0.76″ there (apparent 0.91–1.31″); every body must beat
   it. Main's default ephemeris for them is Keplerian, degrees off. *)
open Celestine
open Celestine_test_support

let read name =
  let ic = open_in ("../fixtures/dynamics/" ^ name ^ ".tsv") in
  let rows = ref [] in
  (try
     while true do
       let l = input_line ic in
       if String.length l > 0 && l.[0] <> '#' then
         Scanf.sscanf l "%f\t%f\t%f\t%f" (fun t x y z -> rows := (t, [| x; y; z |]) :: !rows)
     done
   with End_of_file -> close_in ic);
  let tbl = Hashtbl.create 4096 in
  List.iter (fun (t, v) -> Hashtbl.replace tbl t v) !rows;
  (List.rev !rows, tbl)

(* ICRF → mean ecliptic and equinox of J2000 (module 4's Fukushima–Williams angles at T = 0) *)
let to_ecliptic (x, y, z) =
  let as_ = Float.pi /. 648000.0 in
  let g = Frames_data.fw_gamma.(0) *. as_ and p = Frames_data.fw_phi.(0) *. as_ and s = Frames_data.fw_psi.(0) *. as_ in
  let r3 a (x, y, z) = ((cos a *. x) +. (sin a *. y), (-.sin a *. x) +. (cos a *. y), z) in
  let r1 a (x, y, z) = (x, (cos a *. y) +. (sin a *. z), (-.sin a *. y) +. (cos a *. z)) in
  r3 (-.s) (r1 p (r3 g (x, y, z)))

let bodies = [ ("Chiron", Ephemeris_data.chiron, 0.70); ("Ceres", Ephemeris_data.ceres, 0.83);
               ("Pallas", Ephemeris_data.pallas, 0.77); ("Juno", Ephemeris_data.juno, 0.81);
               ("Vesta", Ephemeris_data.vesta, 0.76) ]

let () =
  let _, earth = read "Earth" in
  print_string "| Body | samples 1800–2200 | max ″ | main precise model max ″ |\n|---|---:|---:|---:|\n";
  List.iter (fun (name, data, main) ->
    let rows, _ = read name in
    let n = ref 0 and worst = ref 0.0 in
    List.iter (fun (t, b) ->
      let y = (t -. 2451545.0) /. 365.25 +. 2000.0 in
      match Hashtbl.find_opt earth t with
      | Some e when y >= 1800.0 && y <= 2200.0 ->
        let hx, hy, hz = to_ecliptic (b.(0) -. e.(0), b.(1) -. e.(1), b.(2) -. e.(2)) in
        let tc = (t -. 2451545.0) /. 36525.0 in
        let s = Array.make 6 0.0 and es = Array.make 6 0.0 in
        Ephemeris_eval.state data tc s;
        Ephemeris_eval.state Ephemeris_data.earth tc es;
        let gx = s.(0) -. es.(0) and gy = s.(1) -. es.(1) and gz = s.(2) -. es.(2) in
        let cx = (gy *. hz) -. (gz *. hy) and cy = (gz *. hx) -. (gx *. hz) and cz = (gx *. hy) -. (gy *. hx) in
        let ang = Float.atan2 (Float.sqrt ((cx *. cx) +. (cy *. cy) +. (cz *. cz))) ((gx *. hx) +. (gy *. hy) +. (gz *. hz)) *. 648000.0 /. Float.pi in
        incr n;
        worst := Float.max !worst ang
      | _ -> ()) rows;
    Printf.printf "| %s | %d | %.3f | %.2f |\n" name !n !worst main;
    check (name ^ " samples") (!n > 1000);
    check (name ^ " beats main's precise model") (!worst < main)) bodies;
  finish ()
