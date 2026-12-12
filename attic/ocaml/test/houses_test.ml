open Celestine

(* Verify the defining Placidus semi-arc equation independently of the
   implementation's iteration, including immediately below the polar circle.
   The hour angle is measured from the local meridian. *)
let () =
  let eps = 23.439291111111 and rad = Float.pi /. 180. in
  List.iter
    (fun lat ->
      for i = 0 to 359 do
        let armc = float i in
        let f = Houses.frame ~latitude:lat ~armc ~obliquity:eps in
        let d = Houses.divide f `placidus in
        assert (d.system = `placidus);
        List.iter
          (fun (j, offset, k) ->
            let l = d.cusps.(j) *. rad in
            let ra = atan2 (sin l *. cos (eps *. rad)) (cos l)
            and dec = asin (sin l *. sin (eps *. rad)) in
            let ad = asin (max (-1.) (min 1. (tan (lat *. rad) *. tan dec))) in
            let err = ra -. (((armc +. offset) *. rad) +. (k *. ad)) in
            assert (abs_float (atan2 (sin err) (cos err)) < 2e-10))
          [ (10, 30., 1. /. 3.); (11, 60., 2. /. 3.); (1, 120., 2. /. 3.); (2, 150., 1. /. 3.) ]
      done)
    [ 0.; 45.; -55.; 90. -. eps -. 1e-8; eps -. 90. +. 1e-8 ]
