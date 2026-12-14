(* Module 2 exam. Calendar: against a naive day-by-day oracle over 1000–3000 CE (stage O for pure
   arithmetic). ΔT: every USNO record point within the stated precision target; inverse TT→UT;
   join continuity; and a hold-out measurement of extrapolation (record cut at 2000.0). *)
open Celestine_test_support
open Celestine.Calendar
open Celestine.Delta_t


let check name ok =
  if not ok then begin
    incr failures;
    if !failures < 20 then Printf.printf "FAIL %s\n" name
  end

(* ---- calendar oracle: walk labels one day at a time from J2000 noon ---- *)
let leap gregorian y = y mod 4 = 0 && ((not gregorian) || y mod 100 <> 0 || y mod 400 = 0)

let month_length gregorian y m =
  match m with
  | 2 -> if leap gregorian y then 29 else 28
  | 4 | 6 | 9 | 11 -> 30
  | _ -> 31

let greg (y, m, d) = (y, m, d) >= (1582, 10, 15)

let next (y, m, d) =
  if (y, m, d) = (1582, 10, 4) then (1582, 10, 15)
  else if d < month_length (greg (y, m, d)) y m then (y, m, d + 1)
  else if m < 12 then (y, m + 1, 1)
  else (y + 1, 1, 1)

let prev (y, m, d) =
  if (y, m, d) = (1582, 10, 15) then (1582, 10, 4)
  else if d > 1 then (y, m, d - 1)
  else if m > 1 then (y, m - 1, month_length (greg (y, m - 1, 1)) y (m - 1))
  else (y - 1, 12, 31)

let calendar () =
  let days = ref 0 in
  let visit (y, m, d) jd =
    incr days;
    let fy = float_of_int y and fm = float_of_int m and fd = float_of_int d in
    let label = Printf.sprintf "%d-%02d-%02d" y m d in
    check ("forward " ^ label) (julian_date fy fm fd 12.0 0.0 0.0 0.0 = jd);
    check ("midnight " ^ label) (julian_date fy fm fd 0.0 0.0 0.0 0.0 = jd -. 0.5);
    let c = from_julian_date (jd -. 0.5 +. 0.75) in
    check ("inverse " ^ label)
      (c.year = y && c.month = m && c.day = d && c.hour = 18 && c.minute = 0
      && Float.abs c.second < 1e-4);
    let c0 = from_julian_date (jd -. 0.5) in
    check ("inverse midnight " ^ label) (c0.year = y && c0.month = m && c0.day = d && c0.hour = 0)
  in
  let rec fwd l jd = if l <= (3000, 12, 31) then (visit l jd; fwd (next l) (jd +. 1.0)) in
  let rec bwd l jd = if l >= (1000, 1, 1) then (visit l jd; bwd (prev l) (jd -. 1.0)) in
  fwd (2000, 1, 1) 2451545.0;
  bwd (prev (2000, 1, 1)) 2451544.0;
  Printf.printf "calendar: %d days 1000–3000 checked forward and inverse\n" !days;
  (* linear clock: hour 84 = 3 days + 12 h, zones, fractional days *)
  let a = julian_date 2026.0 3.0 1.0 84.0 0.0 0.0 0.0 and b = julian_date 2026.0 3.0 4.0 12.0 0.0 0.0 0.0 in
  check "hour 84" (Float.abs (a -. b) < 1e-9);
  let z = julian_date 2000.0 1.0 1.0 12.0 0.0 0.0 5.5 in
  check "zone +5.5" (Float.abs (z -. (2451545.0 -. (5.5 /. 24.0))) < 1e-9);
  check "J2000" (julian_date 2000.0 1.0 1.0 12.0 0.0 0.0 0.0 = 2451545.0)

(* ---- ΔT ---- *)

let delta_t_exam () =
  let module D = Celestine_gen.Decimate in
  let usno = D.read_record "../../gen/inputs/usno_delta_t.tsv" in
  let rows = D.read_spline "../../gen/inputs/smh2016_table_s15.txt" in
  let xs, ys, join = D.combine ~first_year:1000.0 rows usno in
  (* the two published records where both exist but only one is used *)
  let ux, uy = usno in
  Array.iteri
    (fun k x ->
      let y = D.year_of_jd x in
      if y < join then
        Printf.printf "  1657–join: USNO %.1f s vs SMH %.2f s at %.1f (SMH used)\n" uy.(k)
          (D.spline rows y) y)
    ux;
  let worst = ref 0.0 in
  Array.iteri
    (fun k x ->
      let e = Float.abs (delta_t x -. ys.(k)) in
      let tol = Celestine_gen.Decimate.tolerance (Celestine_gen.Decimate.year_of_jd x) in
      if e /. tol > !worst then worst := e /. tol;
      check (Printf.sprintf "record %.3f" x) (e <= tol +. 1e-9))
    xs;
  Printf.printf "ΔT: %d record points (SMH 1000–%.1f, USNO after), worst error / target = %.3f\n"
    (Array.length xs) join !worst;
  (* inverse over 1000–3000 *)
  let worst = ref 0.0 in
  let t = ref 2086302.5 in
  while !t < 2817152.5 do
    let r = Float.abs (to_tt (to_ut !t) -. !t) in
    if r > !worst then worst := r;
    t := !t +. 0.731
  done;
  Printf.printf "TT→UT→TT max residual 1000–3000: %.3e days\n" !worst;
  check "inverse residual" (!worst <= 1e-9);
  (* continuity at the record ends *)
  let knots = Celestine.Delta_t_record.eighths in
  let x0 = 2451545.0 +. (knots.(0) /. 8.0) in
  let xn = 2451545.0 +. (knots.(Array.length knots - 1) /. 8.0) in
  List.iter
    (fun x ->
      let jump = Float.abs (delta_t (x +. 1e-6) -. delta_t (x -. 1e-6)) in
      check (Printf.sprintf "join %.1f" x) (jump < 1e-4))
    [ x0; xn ];
  (* hold-out: rebuild the record up to 2000.0, predict 2000–2026 *)
  let xs, ys = usno in
  let cut = 2451544.5 in
  let n = Array.fold_left (fun a x -> if x <= cut then a + 1 else a) 0 xs in
  let hx = Array.sub xs 0 n and hy = Array.sub ys 0 n in
  let keep = Celestine_gen.Decimate.thin hx hy in
  let kx = Array.map (fun i -> (hx.(i) -. 2451545.0) *. 8.0) keep in
  let ky = Array.map (fun i -> Float.round (hy.(i) *. 1e4)) keep in
  let worst = ref 0.0 and at = ref 0.0 in
  Array.iteri
    (fun k x ->
      if x > cut then begin
        let e = Float.abs (delta_t_with kx ky x -. ys.(k)) in
        if e > !worst then (worst := e; at := x)
      end)
    xs;
  Printf.printf "hold-out (record to 2000.0, predict to 2026.7): max error %.2f s at %.1f\n" !worst
    (Celestine_gen.Decimate.year_of_jd !at);
  List.iter
    (fun y ->
      Printf.printf "  ΔT(%4.0f) = %8.2f s\n" y (delta_t (julian_date y 1.0 1.0 0.0 0.0 0.0 0.0)))
    [ 1000.; 1200.; 1400.; 1600.; 1700.; 1800.; 1900.; 2000.; 2026.; 2050.; 2100.; 2500.; 3000. ];
  Printf.printf "  curvature from physics: %.3f s/cy² (secular LOD %.3f ms/cy)\n"
    (delta_t_accel /. 2.0 *. 1e4) (-.spin_acceleration *. 100.0 *. 86400e3)

let () =
  for m = 0 to 11 do
    let x = float_of_int ((153 * m) + 2) in
    check (Printf.sprintf "month_start %d" m)
      (month_start (float_of_int m) = Float.floor (x /. 5.0)
      && month_start (float_of_int m) = float_of_int (((153 * m) + 2) / 5))
  done;
  List.iter
    (fun (r, d) -> check (Printf.sprintf "reciprocal %g" d) (r = Float.succ (1.0 /. d) && r > 1.0 /. d))
    [ (inv_146097, 146097.0); (inv_7305, 7305.0); (inv_306001, 306001.0) ];
  for e = 4 to 15 do
    check (Printf.sprintf "30.6001 e=%d" e)
      (Float.floor (30.6001 *. float_of_int e) = float_of_int (306001 * e / 10000))
  done;
  calendar ();
  delta_t_exam ();
  if !failures > 0 then (Printf.printf "%d failures\n" !failures; exit 1)
