(* Independent platform trig is the oracle. Cover the full fast interval,
   both sides of quadrant boundaries and the transition to the fallback. *)
let worst = ref 0.
let count = ref 0

let check x =
  let s, c = Harmonics.sin_cos x in
  let check_value actual reference =
    let error = abs_float (actual -. reference) in
    if not (error <= 6e-16) then
      failwith (Printf.sprintf "harmonic at %.17g: %.17g versus %.17g" x actual reference);
    worst := max !worst error
  in
  let sr = sin x and cr = cos x in
  if abs_float x > 1048576. then
    assert (s = sr && c = cr && Harmonics.sine x = sr && Harmonics.cosine x = cr);
  let gs, gc = Phase_grid.sin_cos (Phase_grid.table ()) x in
  check_value gs sr;
  check_value gc cr;
  check_value s sr;
  check_value c cr;
  check_value (Harmonics.sine x) sr;
  check_value (Harmonics.cosine x) cr;
  incr count

let () =
  let limit = 1048576. in
  for i = 0 to 65536 do
    check ((float i -. 32768.) *. (limit /. 32768.));
    check ((float i -. 32768.) *. (Float.pi /. 65536.))
  done;
  for i = -5000 to 5000 do
    let x = float (i * 131) *. (Float.pi *. 0.5) in
    let d = Float.epsilon *. max 1. (abs_float x) in
    check (x -. d);
    check x;
    check (x +. d)
  done;
  (* Both sides of the lookup cell selection boundary. *)
  for i = -1500 to 1500 do
    let x = (float i +. 0.5) *. (Float.pi /. 512.) in
    let d = Float.epsilon *. max 1. (abs_float x) in
    check (x -. d);
    check x;
    check (x +. d)
  done;
  List.iter check
    [ 0.; -0.; 1e-300; -1e-300; limit +. 1e-9; -.limit -. 1e-9; 1e20; -1e100; max_float ];
  List.iter
    (fun x ->
      let s, c = Harmonics.sin_cos x in
      assert (
        Float.is_nan s && Float.is_nan c
        && Float.is_nan (Harmonics.sine x)
        && Float.is_nan (Harmonics.cosine x)))
    [ nan; infinity; neg_infinity ];
  Printf.printf "%d harmonic inputs, max absolute error %.4g\n" !count !worst

let () =
  let table = Phase_grid.table () and rotation = Phase_grid.{ s = 0.; c = 0. } in
  let check steps =
    Phase_grid.evaluate_steps table rotation steps;
    let angle = Float.rem steps 1024. *. Phase_grid.radians_per_step in
    assert (abs_float (rotation.s -. sin angle) <= 1e-15);
    assert (abs_float (rotation.c -. cos angle) <= 1e-15)
  in
  for i = -2048 to 2048 do
    List.iter (fun fraction -> check (float i +. fraction)) [ 0.; 0.125; 0.5; 0.999999 ]
  done;
  List.iter check [ 0x1p53 +. 2.; -0x1p61 +. 512.; 0x1p62; -0x1p63; max_float ]

(* Test-only MPFR vectors use the stored binary64 inputs and coefficients.
   The selected rate has its own oracle; it deliberately omits frequencies. *)
let () =
  let worst = ref 0. in
  Array.iter
    (fun (x, sr, cr) ->
      let s, c = Harmonics.sin_cos x in
      List.iter
        (fun (a, b) ->
          let error = abs_float (a -. b) in
          assert (error <= 6e-16);
          worst := max !worst error)
        [ (s, sr); (c, cr); (Harmonics.sine x, sr); (Harmonics.cosine x, cr) ])
    Oracle.phases;
  let grid = Phase_grid.table () and rotation = Phase_grid.{ s = 0.; c = 0. } in
  Array.iter
    (fun (steps, sn, cs) ->
      Phase_grid.evaluate_steps grid rotation steps;
      assert (abs_float (rotation.s -. sn) <= 1e-15 && abs_float (rotation.c -. cs) <= 1e-15))
    Oracle.steps;
  let series_count = ref 0 in
  let axis ?(mean = 0.) orders cases value_limit rate_limit partial_limit =
    series_count := !series_count + Array.length cases;
    Array.iter
      (fun (tau, value, rate, partial) ->
        let v, d = Harmonics.series ~full:true ~leading:0 ~mean:0. orders tau in
        let vp, dp = Harmonics.series ~full:false ~leading:18 ~mean orders tau in
        assert (v = vp && abs_float (v -. value) <= value_limit);
        assert (
          abs_float (d -. rate) <= rate_limit && abs_float (dp -. partial) <= partial_limit))
      cases
  in
  axis Earth_series.longitude Oracle.longitude 1.70e-11 6.04e-16 4.79e-16;
  axis Earth_series.latitude Oracle.latitude 2.92e-17 6.25e-18 6.08e-18;
  axis Earth_series.radius Oracle.radius 2.33e-14 2.86e-16 2.66e-16;
  axis Solar_series.longitude Oracle.solar 2.09e-11 6.32e-16 4.79e-16;
  axis
    ~mean:Mercury_series.longitude.(1).(0)
    Mercury_series.longitude Oracle.mercury_longitude 6.76e-11 1.56e-13 1.50e-13;
  axis Mercury_series.latitude Oracle.mercury_latitude 5.57e-13 6.20e-14 6.02e-14;
  axis Mercury_series.radius Oracle.mercury_radius 2.96e-13 2.68e-14 2.61e-14;
  Printf.printf "%d MPFR phases, max absolute error %.4g; %d series cases\n"
    (Array.length Oracle.phases) !worst !series_count

(* GridError.combine requires every entry within 4e-16. The reference
   quadrant is rounded to nearest within 2^-54, including both endpoints. *)
let () =
  let table = Phase_grid.table () in
  let worst = ref 0. in
  Array.iteri
    (fun i actual ->
      let j = i mod 512 in
      let x = Quadrant.sine.(min j (512 - j)) in
      let error = abs_float (actual -. if i < 512 then x else -.x) in
      assert (error <= 3.4e-16);
      worst := max !worst error)
    table;
  Printf.printf "%d grid entries, max MPFR difference %.4g\n" (Array.length table) !worst
