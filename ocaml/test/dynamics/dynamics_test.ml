(* Module 3 exam (stage O). Integrator checks: Newtonian energy conservation and step halving.
   Model error: geocentric direction of every body against JPL Horizons (DE441 / JPL small-body
   solutions) over 1000–3000 (small bodies 1600–2500), reported per body and century band. *)
module D = Celestine_oracle.Dynamics

let sys = D.read "../../gen/inputs/epoch_states.tsv"
let failures = ref 0

let check name ok =
  if not ok then begin
    incr failures;
    Printf.printf "FAIL %s\n" name
  end

let read_fixture name =
  let ic = open_in (Printf.sprintf "../fixtures/dynamics/%s.tsv" name) in
  let rows = ref [] in
  (try
     while true do
       let l = input_line ic in
       if String.length l > 0 && l.[0] <> '#' then
         Scanf.sscanf l "%f\t%f\t%f\t%f" (fun t x y z -> rows := (t, [| x; y; z |]) :: !rows)
     done
   with End_of_file -> close_in ic);
  let tbl = Hashtbl.create 8192 in
  List.iter (fun (t, xyz) -> Hashtbl.replace tbl t xyz) !rows;
  tbl

let exam_bodies =
  [ ("Sun", "Sun"); ("Moon", "Moon"); ("Mercury", "Mercury"); ("Venus", "Venus");
    ("Mars-system", "Mars-system"); ("Jupiter-system", "Jupiter-system");
    ("Saturn-system", "Saturn-system"); ("Uranus-system", "Uranus-system");
    ("Neptune-system", "Neptune-system"); ("Pluto-system", "Pluto-system"); ("Chiron", "Chiron");
    ("asteroid-1", "Ceres"); ("asteroid-2", "Pallas"); ("asteroid-3", "Juno"); ("asteroid-4", "Vesta") ]

let earth_ref = read_fixture "Earth"
let refs = List.map (fun (_, f) -> (f, read_fixture f)) exam_bodies

let angle (ax, ay, az) (bx, by, bz) =
  let cx = (ay *. bz) -. (az *. by) and cy = (az *. bx) -. (ax *. bz) and cz = (ax *. by) -. (ay *. bx) in
  Float.atan2 (Float.sqrt ((cx *. cx) +. (cy *. cy) +. (cz *. cz))) ((ax *. bx) +. (ay *. by) +. (az *. bz))
  *. 648000.0 /. Float.pi

(* per body: (max all, max 1800–2200, max 1900–2100, sum sq, count) *)
let stats = Hashtbl.create 16
let earth_i = D.index sys "Earth"

(* Moon diagnostics: signed along-track (longitude-like) error and distance error by epoch *)
let moon_diag = ref []

let visit h s p _v _k =
  let jd = 2451545.0 +. (float_of_int s *. h) in
  match Hashtbl.find_opt earth_ref jd with
  | None -> ()
  | Some e ->
      let year = 2000.0 +. ((jd -. 2451545.0) /. 365.25) in
      List.iter
        (fun (name, file) ->
          match Hashtbl.find_opt (List.assoc file refs) jd with
          | None -> ()
          | Some r ->
              let b = D.index sys name in
              let g k = p.((3 * b) + k) -. p.((3 * earth_i) + k) in
              let err = angle (g 0, g 1, g 2) (r.(0) -. e.(0), r.(1) -. e.(1), r.(2) -. e.(2)) in
              if file = "Moon" then begin
                let rx = r.(0) -. e.(0) and ry = r.(1) -. e.(1) and rz = r.(2) -. e.(2) in
                let rn = Float.sqrt ((rx *. rx) +. (ry *. ry) +. (rz *. rz)) in
                let gn = Float.sqrt ((g 0 *. g 0) +. (g 1 *. g 1) +. (g 2 *. g 2)) in
                (* sign of the angular error from the ecliptic-north component of r × g *)
                let cz = (rx *. g 1) -. (ry *. g 0) and cy = (rz *. g 0) -. (rx *. g 2) in
                let north = (0.9174820621 *. cz) -. (0.3977771559 *. cy) in
                moon_diag := (year, (if north >= 0.0 then err else -.err), (gn -. rn) *. 149597870.7) :: !moon_diag
              end;
              let m, m1, m2, ss, n =
                Option.value (Hashtbl.find_opt stats file) ~default:(0.0, 0.0, 0.0, 0.0, 0)
              in
              Hashtbl.replace stats file
                ( Float.max m err,
                  (if year >= 1800.0 && year <= 2200.0 then Float.max m1 err else m1),
                  (if year >= 1900.0 && year <= 2100.0 then Float.max m2 err else m2),
                  ss +. (err *. err),
                  n + 1 ))
        exam_bodies

(* 0.0625 d: converged; halving it changes the Moon by < 3″ over 1000–3000 (measured once at
   0.03125 d, see ocaml/docs/dynamics.md) *)
let step = try float_of_string (Sys.getenv "ORACLE_STEP") with Not_found -> 0.0625

(* Diagnostics only (never used to choose numbers): ORACLE_SPAN=years, ORACLE_OFF=tides,figure,... *)
let span_years = try float_of_string (Sys.getenv "ORACLE_SPAN") with Not_found -> 1000.0
let off = try String.split_on_char ',' (Sys.getenv "ORACLE_OFF") with Not_found -> []
let opts =
  { D.relativity = not (List.mem "relativity" off); tides = not (List.mem "tides" off);
    oblateness = not (List.mem "oblateness" off); figure = not (List.mem "figure" off);
    cassini = not (List.mem "cassini" off); lagged_tides = not (List.mem "lagged" off);
    moon_tides = not (List.mem "moontides" off) }
let quick = Sys.getenv_opt "ORACLE_QUICK" <> None

let () =
  let h = step in
  let steps = int_of_float (span_years *. 365.2425 /. h) + 1 in
  let t0 = Sys.time () in
  D.integrate ~opts sys ~h ~steps (visit h);
  D.integrate ~opts sys ~h:(-.h) ~steps (visit (-.h));
  Printf.printf "integrated 1000–3000 at h = %.2f d in %.1f s CPU\n" h (Sys.time () -. t0);
  Printf.printf "| Body | geocentric max ″ 1000–3000 | max ″ 1800–2200 | max ″ 1900–2100 | RMS ″ | epochs |\n|---|---:|---:|---:|---:|---:|\n";
  List.iter
    (fun (_, file) ->
      match Hashtbl.find_opt stats file with
      | Some (m, m1, m2, ss, n) ->
          Printf.printf "| %s | %.3f | %.3f | %.3f | %.3f | %d |\n" file m m1 m2 (Float.sqrt (ss /. float_of_int n)) n
      | None -> ())
    exam_bodies;
  let bins = Hashtbl.create 32 in
  List.iter
    (fun (y, e, dr) ->
      let c = Float.floor (y /. 100.0) *. 100.0 in
      let (lo, hi, rmax) = Option.value (Hashtbl.find_opt bins c) ~default:(infinity, neg_infinity, 0.0) in
      Hashtbl.replace bins c (Float.min lo e, Float.max hi e, Float.max rmax (Float.abs dr)))
    !moon_diag;
  List.iter
    (fun c ->
      match Hashtbl.find_opt bins c with
      | Some (lo, hi, r) -> Printf.printf "  Moon %4.0f–%4.0f: signed error %9.2f … %9.2f ″, |Δr| ≤ %8.2f km\n" c (c +. 100.0) lo hi r
      | None -> ())
    (List.init 21 (fun i -> 1000.0 +. (100.0 *. float_of_int i)));
  if quick then exit 0;
  (* integrator: step halving over ±100 years, Moon geocentric direction *)
  let span = 36525.0 in
  let record h =
    let tbl = Hashtbl.create 1024 in
    let m = D.index sys "Moon" in
    let every = int_of_float (16.0 /. Float.abs h) in
    D.integrate ~opts sys ~h ~steps:(int_of_float (span /. Float.abs h)) (fun s p _ _ ->
        if s mod every = 0 then
          Hashtbl.replace tbl (float_of_int s *. h)
            ( p.(3 * m) -. p.(3 * earth_i),
              p.((3 * m) + 1) -. p.((3 * earth_i) + 1),
              p.((3 * m) + 2) -. p.((3 * earth_i) + 2) ));
    tbl
  in
  if Sys.getenv_opt "ORACLE_THREEWAY" <> None then
    List.iter (fun dir ->
      let a = record (step *. dir) and b = record (step *. 0.5 *. dir) and c = record (step *. 0.25 *. dir) in
      let cmp x y = let w = ref 0.0 in Hashtbl.iter (fun t v -> match Hashtbl.find_opt y t with Some u -> w := Float.max !w (angle v u) | None -> ()) x; !w in
      Printf.printf "dir %+.0f: h vs h/4 %.3e″, h/2 vs h/4 %.3e″, h vs h/2 %.3e″\n" dir (cmp a c) (cmp b c) (cmp a b)) [ 1.0; -1.0 ];
  List.iter
    (fun dir ->
      let a = record (step *. dir) and b = record (step *. 0.5 *. dir) in
      let worst = ref 0.0 in
      Hashtbl.iter (fun t x -> match Hashtbl.find_opt b t with Some y -> worst := Float.max !worst (angle x y) | None -> ()) a;
      Printf.printf "step halving (Moon, %+.0f years): %.2e ″\n" (100.0 *. dir) !worst;
      (* integration error budget of the oracle at h = 0.0625 d: < 0.1″ per century for the Moon *)
      check "step halving" (!worst < 0.1))
    [ 1.0; -1.0 ];
  (* integrator: Newtonian energy over 100 years *)
  let opts = { D.relativity = false; tides = false; oblateness = false; figure = false; cassini = false; lagged_tides = false; moon_tides = false } in
  let e0 = ref nan and e1 = ref nan in
  let steps = int_of_float (36525.0 /. step) in
  D.integrate ~opts sys ~h:step ~steps (fun s p v _ ->
      if s = 0 then e0 := D.energy sys p v;
      if s = steps then e1 := D.energy sys p v);
  let rel = Float.abs ((!e1 -. !e0) /. !e0) in
  Printf.printf "Newtonian energy drift over 100 years: %.2e (relative)\n" rel;
  check "energy" (rel < 1e-10);
  if !failures > 0 then exit 1
