let () =
  let module T = Propagation_trial.Trial in
  let times =
    [| 2451545.; 2451543.; 2451545.001; 2451546.9999; 2440000.25; 2460000.75; 2451543. |]
  in
  let queries =
    Array.init (5 * Array.length times) (fun i -> (10 + (i mod 5), times.(i / 5)))
  in
  let positions = T.batch 2. queries in
  Array.iteri (fun i (body, jd) -> assert (positions.(i) = T.scan 2. body jd)) queries
