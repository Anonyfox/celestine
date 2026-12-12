(* Thin a measured record for linear interpolation (Spec.Time.interp): keep the fewest knots,
   greedily, such that every dropped record point is reproduced within its tolerance. Knots are
   record points, so kept values are exact. Deterministic in the inputs. *)

(** Precision target of the reconstructed ΔT, seconds, by year (Spec.Time.interp). Half of main's
    measured maximum error per era (1800–1899: 1.35 s, 1900–1954: 0.32 s, 1955–: 0.104 s); before
    1800 the USNO record is published in whole seconds, so 1 s. Targets, not tuned on test data. *)
let tolerance year =
  if year < 1800.0 then 1.0 else if year < 1900.0 then 0.6 else if year < 1955.0 then 0.15 else 0.05

let year_of_jd jd = 2000.0 +. ((jd -. 2451545.0) /. 365.25)

(** [thin xs ys] returns the indices of the kept knots. *)
let thin (xs : float array) (ys : float array) =
  let n = Array.length xs in
  let kept = ref [ 0 ] and i = ref 0 in
  while !i < n - 1 do
    let fits j =
      let ok = ref true and k = ref (!i + 1) in
      while !ok && !k < j do
        let w = (xs.(!k) -. xs.(!i)) /. (xs.(j) -. xs.(!i)) in
        let v = ys.(!i) +. ((ys.(j) -. ys.(!i)) *. w) in
        if Float.abs (v -. ys.(!k)) > tolerance (year_of_jd xs.(!k)) then ok := false;
        incr k
      done;
      !ok
    in
    let j = ref (!i + 1) in
    while !j + 1 < n && fits (!j + 1) do
      incr j
    done;
    kept := !j :: !kept;
    i := !j
  done;
  Array.of_list (List.rev !kept)

(** Stephenson, Morrison & Hohenkerk 2016, Table S15: rows (K_i, K_i+1, a0..a3), evaluated as the
    table's notes state: t = (Y − K_i)/(K_i+1 − K_i), ΔT = a0 + a1 t + a2 t² + a3 t³. *)
let read_spline path =
  let ic = open_in path in
  let rows = ref [] in
  (try
     while true do
       let line = input_line ic in
       try
         Scanf.sscanf line " %d %f %f %f %f %f %f" (fun _ k0 k1 a0 a1 a2 a3 ->
             rows := (k0, k1, a0, a1, a2, a3) :: !rows)
       with _ -> ()
     done
   with End_of_file -> close_in ic);
  Array.of_list (List.rev !rows)

let spline rows y =
  let r = ref nan in
  Array.iter
    (fun (k0, k1, a0, a1, a2, a3) ->
      if Float.is_nan !r && k0 <= y && y <= k1 then
        let t = (y -. k0) /. (k1 -. k0) in
        r := a0 +. (t *. (a1 +. (t *. (a2 +. (t *. a3))))))
    rows;
  !r

(** The combined measured record: annual SMH samples from [first_year] until the first USNO epoch
    where both agree within [tolerance]; USNO from there. Values on the generator's integer grids. *)
let combine ~first_year rows (xs, ys) =
  let jd_of_year y = 2451545.0 +. ((y -. 2000.0) *. 365.25) in
  let n = Array.length xs in
  let rec join i =
    if i >= n then failwith "SMH and USNO never agree"
    else
      let y = year_of_jd xs.(i) in
      if Float.abs (spline rows y -. ys.(i)) <= tolerance y then i else join (i + 1)
  in
  let j = join 0 in
  let join_year = year_of_jd xs.(j) in
  let years = List.init (int_of_float (Float.ceil (join_year -. first_year))) (fun k -> first_year +. float_of_int k) in
  let years = List.filter (fun y -> y < join_year) years in
  let sx = Array.of_list (List.map jd_of_year years) in
  let sy = Array.of_list (List.map (fun y -> Float.round (spline rows y *. 1e4) /. 1e4) years) in
  (Array.append sx (Array.sub xs j (n - j)), Array.append sy (Array.sub ys j (n - j)), join_year)

(** Read "JD×8 <tab> ΔT×10⁴" lines, skipping '#' comments. *)
let read_record path =
  let ic = open_in path in
  let xs = ref [] and ys = ref [] in
  (try
     while true do
       let line = input_line ic in
       if String.length line > 0 && line.[0] <> '#' then
         Scanf.sscanf line "%d\t%d" (fun j v ->
             xs := (float_of_int j /. 8.0) :: !xs;
             ys := (float_of_int v /. 1e4) :: !ys)
     done
   with End_of_file -> close_in ic);
  (Array.of_list (List.rev !xs), Array.of_list (List.rev !ys))
