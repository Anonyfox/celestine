(* Rung 1 tests: Spec.Numerics properties on binary64, exhaustively at the edges and on a
   seeded sweep. Reference = the real-number definitions evaluated in extended care. *)
open Celestine.Numerics

let failures = ref 0

let check name ok =
  if not ok then begin
    incr failures;
    Printf.printf "FAIL %s\n" name
  end

let in_range y = y >= 0.0 && y < 360.0

(* congruence: (x - y) / 360 is an integer, checked to the exactness float allows *)
let congruent x y =
  let q = (x -. y) /. 360.0 in
  Float.abs (q -. Float.round q) <= 1e-9 *. Float.max 1.0 (Float.abs q)

let () =
  let edges =
    [ 0.0; -0.0; 360.0; -360.0; 720.0; 359.99999999999994; -1e-300; -5e-324; 1e-300; -1e-15;
      -359.99999999999994; 180.0; -180.0; 1e15; -1e15; 123456.789; Float.pred 360.0;
      Float.succ (-360.0) ]
  in
  let sweep = Random.State.make [| 0x5eed |] in
  let xs =
    edges
    @ List.init 200_000 (fun _ ->
        let m = Random.State.float sweep 2.0 -. 1.0 in
        let e = Random.State.int sweep 12 in
        m *. (10.0 ** float_of_int e))
  in
  List.iter
    (fun x ->
      let y = norm_deg x in
      check (Printf.sprintf "norm_deg range %h" x) (in_range y);
      check (Printf.sprintf "norm_deg congruence %h" x) (congruent x y);
      let s = signed_deg x in
      check (Printf.sprintf "signed_deg range %h" x) (s >= -180.0 && s < 180.0);
      check (Printf.sprintf "signed_deg congruence %h" x) (congruent x s))
    xs;
  check "norm_deg nan" (Float.is_nan (norm_deg Float.nan));
  (* horner equals the power sum *)
  let c = [| 1.5; -2.0; 0.25; 3.0e-3; -7.0e-6 |] in
  List.iter
    (fun t ->
      let direct = ref 0.0 in
      Array.iteri (fun i ci -> direct := !direct +. (ci *. (t ** float_of_int i))) c;
      check (Printf.sprintf "horner %g" t)
        (Float.abs (horner c t -. !direct) <= 1e-12 *. Float.max 1.0 (Float.abs !direct)))
    [ 0.0; 1.0; -1.0; 0.3; 2.5; -4.0 ];
  check "horner empty" (horner [||] 3.0 = 0.0);
  (* rotation recurrence vs libm, up to the largest multiplier later rungs use (k < 64) *)
  let n = 64 in
  let sn = Array.make n 0.0 and cs = Array.make n 0.0 in
  let worst = ref 0.0 in
  for i = 0 to 9_999 do
    let x = (float_of_int i *. 0.000628318) -. 3.14159 in
    sin_cos_multiples (sin x) (cos x) n sn cs;
    for k = 0 to n - 1 do
      let kx = float_of_int k *. x in
      worst := Float.max !worst (Float.abs (sn.(k) -. sin kx));
      worst := Float.max !worst (Float.abs (cs.(k) -. cos kx))
    done
  done;
  Printf.printf "sin_cos_multiples max abs error k<64: %.3e\n" !worst;
  check "sin_cos_multiples error" (!worst < 1e-13);
  if !failures > 0 then exit 1

let () = assert (Celestine.Numerics.pi = Float.pi)
