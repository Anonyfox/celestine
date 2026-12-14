(* Module 11 search layer (Spec.Search) on synthetic functions with known events: polynomials,
   sums of sines with retrograde loops and stations, near-tangencies, events at the interval
   ends, the 360° wrap. Independent oracle: the exact formula scanned densely and bisected. Checks:
   every event found, none spurious, directions, timing within tol, refinement evaluations within
   the proven bound (Spec.Search.halvings_enough). *)
open Celestine
open Celestine_test_support


let check name ok =
  if not ok then begin
    incr failures;
    if !failures < 40 then Printf.printf "FAIL %s\n%!" name
  end

let tol = 1e-9

(* closure from exact value and rate; [wrap] reduces the value to [0, 360) like an ephemeris *)
let mk ?(wrap = false) ?(rate_noise = fun _ -> 0.0) lam dlam t (s : Search.sample) =
  let v = lam t in
  s.value <- (if wrap then Numerics.norm_deg v else v);
  s.rate <- dlam t +. rate_noise t

(* ---- oracle: dense scan of the exact (unwrapped) function, bisection on each sign change ---- *)

let bisect g a b =
  let a = ref a and b = ref b in
  let ga = g !a < 0.0 in
  for _ = 1 to 200 do
    let m = 0.5 *. (!a +. !b) in
    if g m < 0.0 = ga then a := m else b := m
  done;
  0.5 *. (!a +. !b)

(* crossings of levels alpha_i + 360k (periodic) or alpha_i: (t, dir, i) sorted *)
let oracle_crossings ?(periodic = true) lam targets t0 t1 dt =
  let out = ref [] in
  let n = int_of_float (Float.ceil ((t1 -. t0) /. dt)) in
  let prev = ref (lam t0) and tp = ref t0 in
  for j = 1 to n do
    let t = if j = n then t1 else t0 +. (float j *. dt) in
    let v = lam t in
    let lo = Float.min !prev v and hi = Float.max !prev v in
    Array.iteri
      (fun i a ->
        let k0 = if periodic then Float.ceil ((lo -. a) /. 360.0) else 0.0 in
        let k1 = if periodic then Float.floor ((hi -. a) /. 360.0) else 0.0 in
        let k = ref k0 in
        while !k <= k1 do
          let lv = a +. (360.0 *. !k) in
          (* half-open toward the new sample: a level hit exactly at a sample counts once *)
          if (v > !prev && lo < lv && lv <= hi) || (v < !prev && lo <= lv && lv < hi) then begin
            let tc = bisect (fun x -> lam x -. lv) !tp t in
            out := (tc, (if v > !prev then 1 else -1), i) :: !out
          end;
          k := !k +. 1.0
        done)
      targets;
    prev := v;
    tp := t
  done;
  List.sort compare !out

let oracle_zeros g t0 t1 dt =
  let out = ref [] in
  let n = int_of_float (Float.ceil ((t1 -. t0) /. dt)) in
  let prev = ref (g t0) and tp = ref t0 in
  for j = 1 to n do
    let t = if j = n then t1 else t0 +. (float j *. dt) in
    let v = g t in
    if (v < 0.0 && !prev > 0.0) || (v > 0.0 && !prev < 0.0) then
      out := (bisect g !tp t, if v > 0.0 then 1 else -1) :: !out;
    prev := v;
    tp := t
  done;
  List.sort compare !out

let compare_crossings name (ev : Search.events) expected slack =
  let got =
    Array.to_list
      (Array.mapi (fun j t -> (t, ev.directions.(j), ev.targets.(j))) ev.times)
  in
  let ng = List.length got and ne = List.length expected in
  check (Printf.sprintf "%s: %d events, expected %d" name ng ne) (ng = ne);
  if ng = ne then
    List.iter2
      (fun (t, d, i) (te, de, ie) ->
        check
          (Printf.sprintf "%s: event at %.12f (dir %d, target %d) vs %.12f (dir %d, target %d)" name t
             d i te de ie)
          (Float.abs (t -. te) <= slack && d = de && i = ie))
      got expected

let compare_zeros name (ev : Search.events) expected slack =
  let got = Array.to_list (Array.mapi (fun j t -> (t, ev.directions.(j))) ev.times) in
  let ng = List.length got and ne = List.length expected in
  check (Printf.sprintf "%s: %d zeros, expected %d" name ng ne) (ng = ne);
  if ng = ne then
    List.iter2
      (fun (t, d) (te, de) ->
        check
          (Printf.sprintf "%s: zero at %.12f (dir %d) vs %.12f (dir %d)" name t d te de)
          (Float.abs (t -. te) <= slack && d = de))
      got expected

let max_err = ref 0.0

let track_err (ev : Search.events) expected =
  if Array.length ev.times = List.length expected then
    List.iteri (fun j e -> max_err := Float.max !max_err (Float.abs (ev.times.(j) -. e))) expected

(* ---- polynomials ---- *)

let polynomials () =
  (* f = t³ − 3t: extrema ±2 at t = ∓1; |f''| = 6|t| ≤ 18 on [−3, 3] *)
  let lam t = (t *. t *. t) -. (3.0 *. t) and dlam t = (3.0 *. t *. t) -. 3.0 in
  let targets = [| -2.5; -1.0; 0.0; 0.5; 1.0; 1.999999; 2.5 |] in
  let ev =
    Search.crossings ~f:(mk lam dlam) ~targets ~periodic:false ~t0:(-3.0) ~t1:3.0 ~curvature:18.0
      ~rate_error:0.0 ~tol
  in
  let expected = oracle_crossings ~periodic:false lam targets (-3.0) 3.0 1e-5 in
  compare_crossings "cubic" ev expected 2e-9;
  (* the near-tangency 1.999999: two crossings 1.15e-3 apart around t = −1 *)
  check "cubic near-tangency pair"
    (List.length (List.filter (fun (_, _, i) -> i = 5) expected) = 3);
  Printf.printf "cubic: %d crossings, %d evaluations (%.1f per event)\n" (Array.length ev.times)
    ev.evaluations
    (float ev.evaluations /. float (Array.length ev.times));
  (* exact tangency: f − 2 = (t + 1)² (t − 2) ≤ 0 on [−3, 2]: the only sign change is t = 2.
     At t = −1 the rounded cubic may touch 2 itself; by the at-or-above convention that is an
     up/down pair at one instant, never a single event. *)
  let ev =
    Search.crossings ~f:(mk lam dlam) ~targets:[| 2.0 |] ~periodic:false ~t0:(-3.0) ~t1:3.0
      ~curvature:18.0 ~rate_error:0.0 ~tol
  in
  let n = Array.length ev.times in
  let pairs_ok = ref true in
  for j = 0 to n - 2 do
    if j mod 2 = 0 && not (ev.directions.(j) = 1 && ev.directions.(j + 1) = -1
                          && Float.abs (ev.times.(j) +. 1.0) < 1e-6
                          && Float.abs (ev.times.(j + 1) +. 1.0) < 1e-6) then pairs_ok := false
  done;
  check
    (Printf.sprintf "tangency: %d events (%s)" n
       (String.concat ", " (Array.to_list (Array.mapi (fun j t -> Printf.sprintf "%.12f/%d" t ev.directions.(j)) ev.times))))
    (n mod 2 = 1 && !pairs_ok && Float.abs (ev.times.(n - 1) -. 2.0) <= 2e-9 && ev.directions.(n - 1) = 1);
  (* stations of the cubic (zeros of f' at ±1), and its zeros by sign changes *)
  let ev = Search.extrema ~f:(mk lam dlam) ~periodic:false ~t0:(-3.0) ~t1:3.0 ~step:1.5 ~tol in
  compare_zeros "cubic extrema" ev [ (-1.0, -1); (1.0, 1) ] 2e-9;
  check "cubic extremum values"
    (Array.length ev.values = 2
    && Float.abs (ev.values.(0) -. 2.0) < 1e-12
    && Float.abs (ev.values.(1) +. 2.0) < 1e-12);
  let ev = Search.roots ~f:(mk lam dlam) ~t0:(-3.0) ~t1:3.0 ~step:1.0 ~tol in
  let r3 = Float.sqrt 3.0 in
  compare_zeros "cubic roots" ev [ (-.r3, 1); (0.0, -1); (r3, 1) ] 2e-9

(* ---- events at the interval ends and on sample points ---- *)

let ends () =
  let lin t = t -. 1.0 and one _ = 1.0 in
  let c t0 t1 =
    Search.crossings ~f:(mk lin one) ~targets:[| 0.0 |] ~periodic:false ~t0 ~t1 ~curvature:1e-9
      ~rate_error:0.0 ~tol
  in
  let ev = c 1.0 3.0 in
  check "crossing at t0" (Array.length ev.times = 1 && ev.times.(0) = 1.0 && ev.directions.(0) = 1);
  let ev = c (-1.0) 1.0 in
  check "crossing at t1" (Array.length ev.times = 1 && Float.abs (ev.times.(0) -. 1.0) <= 1e-9);
  let ev = c 1.5 3.0 in
  check "no crossing after" (Array.length ev.times = 0);
  let ev = c 1.0 1.0 in
  check "zero-length interval on the event" (Array.length ev.times = 1);
  (* f = t, integer targets, samples landing on levels *)
  let id t = t in
  let targets = Array.init 10 float in
  let ev =
    Search.crossings ~f:(mk id one) ~targets ~periodic:false ~t0:0.0 ~t1:9.0 ~curvature:1e-12
      ~rate_error:0.0 ~tol
  in
  compare_crossings "integer levels" ev (List.init 10 (fun i -> (float i, 1, i))) 1e-9;
  Printf.printf "f = t over 10 levels: %d evaluations\n" ev.evaluations;
  let r t0 t1 = Search.roots ~f:(mk lin one) ~t0 ~t1 ~step:0.25 ~tol in
  check "root at t0" (Array.length (r 1.0 2.0).times = 1 && (r 1.0 2.0).times.(0) = 1.0);
  check "root at t1" (Array.length (r 0.0 1.0).times = 1 && (r 0.0 1.0).times.(0) = 1.0);
  check "root on a sample" (Array.length (r 0.0 2.0).times = 1 && (r 0.0 2.0).times.(0) = 1.0)

(* ---- the 360° wrap ---- *)

let wrap () =
  let up t = 350.0 +. (2.0 *. t) and two _ = 2.0 in
  let ev =
    Search.crossings ~f:(mk ~wrap:true up two) ~targets:[| 0.0; 5.0 |] ~periodic:true ~t0:0.0
      ~t1:200.0 ~curvature:1e-9 ~rate_error:0.0 ~tol
  in
  compare_crossings "wrap upward" ev (oracle_crossings up [| 0.0; 5.0 |] 0.0 200.0 0.01) 1e-9;
  check "wrap upward first" (Array.length ev.times > 1 && Float.abs (ev.times.(0) -. 5.0) < 1e-9);
  let down t = 10.0 -. (3.0 *. t) and m3 _ = -3.0 in
  let targets = [| 5.0; 355.0 |] in
  let ev =
    Search.crossings ~f:(mk ~wrap:true down m3) ~targets ~periodic:true ~t0:0.0 ~t1:250.0
      ~curvature:1e-9 ~rate_error:0.0 ~tol
  in
  compare_crossings "wrap downward" ev (oracle_crossings down targets 0.0 250.0 0.01) 1e-9;
  (* one target, slow body hovering around 0° *)
  let hover t = 0.3 *. Float.sin (0.1 *. t) and dh t = 0.03 *. Float.cos (0.1 *. t) in
  let ev =
    Search.crossings ~f:(mk ~wrap:true hover dh) ~targets:[| 0.0 |] ~periodic:true ~t0:1.0
      ~t1:200.0 ~curvature:0.003 ~rate_error:0.0 ~tol
  in
  compare_crossings "hover at 0°" ev (oracle_crossings hover [| 0.0 |] 1.0 200.0 0.01) 1e-9

(* ---- sums of sines: retrograde loops, stations ---- *)

let lcg = ref 0x5eed

let rand () =
  lcg := ((!lcg * 1103515245) + 12345) land 0x3fffffff;
  float !lcg /. float 0x40000000

let sines () =
  let worst_station_gap = ref infinity in
  let total_ev = ref 0 and total_events = ref 0 and total_st_ev = ref 0 and total_st = ref 0 in
  let max_refine = ref 0 and bound_ok = ref true in
  for seed = 1 to 40 do
    let v = 0.3 +. (1.5 *. rand ()) and c0 = 360.0 *. rand () in
    let terms =
      Array.init 3 (fun _ ->
          let w = 0.02 +. (0.3 *. rand ()) in
          let a = (0.2 +. (1.2 *. rand ())) *. v /. w in
          (a, w, 6.3 *. rand ()))
    in
    let lam t =
      Array.fold_left (fun acc (a, w, p) -> acc +. (a *. Float.sin ((w *. t) +. p))) (c0 +. (v *. t)) terms
    and dlam t =
      Array.fold_left (fun acc (a, w, p) -> acc +. (a *. w *. Float.cos ((w *. t) +. p))) v terms
    in
    let m = Array.fold_left (fun acc (a, w, _) -> acc +. (a *. w *. w)) 0.0 terms in
    let t0 = 1000.0 *. rand () in
    let t1 = t0 +. 400.0 in
    let targets = Array.init 12 (fun i -> 30.0 *. float i) in
    (* crossings of the 12 cusps; half the seeds with an inexact rate *)
    let er = if seed mod 2 = 0 then 1e-6 else 0.0 in
    let rate_noise t = er *. Float.sin (7.0 *. t) in
    let ev =
      Search.crossings ~f:(mk ~wrap:true ~rate_noise lam dlam) ~targets ~periodic:true ~t0 ~t1
        ~curvature:m ~rate_error:er ~tol
    in
    let expected = oracle_crossings lam targets t0 t1 2e-3 in
    compare_crossings (Printf.sprintf "sines seed %d" seed) ev expected 2e-9;
    track_err ev (List.map (fun (t, _, _) -> t) expected);
    total_ev := !total_ev + ev.evaluations;
    total_events := !total_events + List.length expected;
    (* stations by the separation scan, step below the oracle's smallest gap *)
    let zs = oracle_zeros dlam t0 t1 1e-3 in
    let rec gaps = function a :: (b :: _ as r) -> (fst b -. fst a) :: gaps r | _ -> [] in
    let g = List.fold_left Float.min infinity (gaps zs) in
    worst_station_gap := Float.min !worst_station_gap g;
    if g > 0.5 then begin
      let step = Float.min 40.0 (0.9 *. g) in
      let ev = Search.extrema ~f:(mk ~wrap:true lam dlam) ~periodic:true ~t0 ~t1 ~step ~tol in
      compare_zeros (Printf.sprintf "stations seed %d" seed) ev zs 2e-9;
      let samples = int_of_float (Float.ceil ((t1 -. t0) /. step)) + 1 in
      let refine = ev.evaluations - samples in
      let per = if zs = [] then 0 else refine / List.length zs in
      max_refine := max !max_refine per;
      (* proven: at most 5 ceil(log2(step / 2tol)) per station (+ one group of slack) *)
      let k = int_of_float (Float.ceil (Float.log2 (step /. (2.0 *. tol)))) in
      if refine > List.length zs * ((5 * k) + 5) then bound_ok := false;
      total_st_ev := !total_st_ev + refine;
      total_st := !total_st + List.length zs;
      (* values at the stations: the oracle's value at the oracle's time, reduced *)
      List.iteri
        (fun j (te, _) ->
          if j < Array.length ev.values then
            check
              (Printf.sprintf "station value seed %d" seed)
              (Float.abs (Numerics.signed_deg (ev.values.(j) -. lam te)) < 1e-9))
        zs
    end
  done;
  check "refinement within the proven bound" !bound_ok;
  Printf.printf
    "sums of sines (40 seeds × 400 d, 12 cusps): %d crossings, %.2f evaluations per crossing; %d \
     stations, %.2f refinement evaluations per station (max %d); smallest station gap %.3f\n"
    !total_events
    (float !total_ev /. float !total_events)
    !total_st
    (float !total_st_ev /. float (max 1 !total_st))
    !max_refine !worst_station_gap

(* ---- one bracket at a time: refinement evaluations against Spec.Search.halvings_enough ---- *)

let per_bracket () =
  let lam t = t +. (20.0 *. Float.sin (0.2 *. t)) and dlam t = 1.0 +. (4.0 *. Float.cos (0.2 *. t)) in
  let worst = ref 0 and total = ref 0 and count = ref 0 in
  List.iter
    (fun w ->
      let t = ref 0.0 in
      while !t < 2000.0 do
        let ev = Search.extrema ~f:(mk lam dlam) ~periodic:false ~t0:!t ~t1:(!t +. w) ~step:w ~tol in
        if Array.length ev.times = 1 then begin
          let refine = ev.evaluations - 2 in
          let k = int_of_float (Float.ceil (Float.log2 (w /. (2.0 *. tol)))) in
          check (Printf.sprintf "bracket [%g, %g]: %d evaluations > %d" !t (!t +. w) refine ((5 * k) + 5))
            (refine <= (5 * k) + 5);
          worst := max !worst refine;
          total := !total + refine;
          incr count
        end;
        t := !t +. w
      done)
    [ 0.37; 1.3; 4.1; 12.9 ];
  Printf.printf "single-station brackets (0.37–12.9 wide, tol 1e-9): %d, %.2f refinement evaluations on average, worst %d (proven cap %d)
"
    !count (float !total /. float !count) !worst
    ((5 * int_of_float (Float.ceil (Float.log2 (12.9 /. (2.0 *. tol))))) + 5)

(* ---- roots of sin by the separation scan ---- *)

let sine_roots () =
  let ev = Search.roots ~f:(mk Float.sin Float.cos) ~t0:0.5 ~t1:100.0 ~step:3.0 ~tol in
  let expected = List.init 31 (fun k -> (float (k + 1) *. Float.pi, if (k + 1) mod 2 = 0 then 1 else -1)) in
  compare_zeros "sin roots" ev expected 2e-9;
  Printf.printf "sin roots: %d zeros, %d evaluations\n" (Array.length ev.times) ev.evaluations

let () =
  polynomials ();
  ends ();
  wrap ();
  sines ();
  per_bracket ();
  sine_roots ();
  Printf.printf "largest crossing time error vs oracle: %.3e (tol %.0e)\n" !max_err tol;
  if !failures > 0 then (
    Printf.printf "%d failures\n" !failures;
    exit 1)
