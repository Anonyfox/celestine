(* Spec.Orbit round trip: state → elements → state, over random bound orbits (e up to 0.6,
   all inclinations short of retrograde-polar). *)
open Celestine_core
open Celestine_test_support

let () =
  let rng = Random.State.make [| 7 |] in
  let worst_r = ref 0.0 and worst_v = ref 0.0 in
  for _ = 1 to 100_000 do
    let mu = 2.959122082855911e-4 in
    let a = 0.3 +. Random.State.float rng 40.0 and e = Random.State.float rng 0.6 in
    let i = Random.State.float rng 2.5 and om = Random.State.float rng 6.283 and w = Random.State.float rng 6.283 in
    let lam = Random.State.float rng 100.0 -. 50.0 in
    let tn = Float.tan (i /. 2.0) in
    let el = [| a; e *. Float.sin (om +. w); e *. Float.cos (om +. w); tn *. Float.sin om; tn *. Float.cos om; lam |] in
    let s = Array.make 6 0.0 in
    Orbit.state mu el.(0) el.(1) el.(2) el.(3) el.(4) el.(5) 50 s;
    let e2 = Orbit.elements_of_state mu s in
    let s2 = Array.make 6 0.0 in
    Orbit.state mu e2.(0) e2.(1) e2.(2) e2.(3) e2.(4) e2.(5) 50 s2;
    let d i = Float.abs (s.(i) -. s2.(i)) in
    let rn = Float.sqrt ((s.(0) *. s.(0)) +. (s.(1) *. s.(1)) +. (s.(2) *. s.(2))) in
    let vn = Float.sqrt ((s.(3) *. s.(3)) +. (s.(4) *. s.(4)) +. (s.(5) *. s.(5))) in
    worst_r := Float.max !worst_r ((d 0 +. d 1 +. d 2) /. rn);
    worst_v := Float.max !worst_v ((d 3 +. d 4 +. d 5) /. vn)
  done;
  Printf.printf "orbit round trip: max relative position %.2e, velocity %.2e\n" !worst_r !worst_v;
  check "orbit round trip" (!worst_r <= 1e-12 && !worst_v <= 1e-12);
  (* the engine's Kepler solver (Halley steps by rotation, Celestine.Ephemeris_eval.kepler_sin_cos)
     against 60 Newton steps with libm sin/cos, e up to 0.45, λ in [−40, 40] rad; and the
     a-posteriori certificate |F − F*| ≤ |clock F − λ| / (1 − e) (Spec.Orbit.residual) on its
     result, with F recovered from (sin F, cos F) *)
  let worst_sc = ref 0.0 and worst_res = ref 0.0 in
  let seed = ref 3 in
  let rnd () = seed := (!seed * 1103515245 + 12345) land 0x3fffffff; float_of_int !seed /. float_of_int 0x40000000 in
  let o = [| 0.0; 0.0 |] in
  for _ = 1 to 200_000 do
    let e = 0.45 *. rnd () and w = 2.0 *. Float.pi *. rnd () and lam = (rnd () -. 0.5) *. 80.0 in
    let h = e *. Float.sin w and k = e *. Float.cos w in
    let f = Orbit.eccentric_longitude lam h k 60 in
    Celestine.Ephemeris_eval.kepler_sin_cos lam h k o;
    worst_sc := Float.max !worst_sc (Float.max (Float.abs (o.(0) -. Float.sin f)) (Float.abs (o.(1) -. Float.cos f)));
    let fr = lam +. Float.atan2 ((o.(0) *. Float.cos lam) -. (o.(1) *. Float.sin lam)) ((o.(1) *. Float.cos lam) +. (o.(0) *. Float.sin lam)) in
    let clock = fr +. (h *. Float.cos fr) -. (k *. Float.sin fr) in
    worst_res := Float.max !worst_res (Float.abs (clock -. lam) /. (1.0 -. e))
  done;
  Printf.printf "Halley rotor vs 60 Newton steps: max |Δ sin|, |Δ cos| %.2e; certificate |F − F*| ≤ %.2e rad\n" !worst_sc !worst_res;
  check "Halley rotor" (!worst_sc < 1e-13);
  check "Halley certificate" (!worst_res < 1e-12);
  finish ()
