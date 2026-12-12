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
