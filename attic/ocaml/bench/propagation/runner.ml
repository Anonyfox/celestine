let () =
  let module T = Propagation_trial.Trial in
  let nutation = Array.mem "true" Sys.argv in
  let start = Unix.gettimeofday () in
  let scan =
    if Sys.argv.(1) = "fit" then Propagation_trial.Fitted.scan nutation
    else T.scan ~nutation (float_of_string Sys.argv.(1))
  in
  if Array.mem "bench" Sys.argv then begin
    let jd = float_of_string Sys.argv.(3) and days = int_of_string Sys.argv.(4) in
    let bodies = int_of_string Sys.argv.(5) and stride = float_of_string Sys.argv.(6) in
    let sum = ref 0. in
    for i = 0 to days - 1 do
      for b = 10 to 9 + bodies do
        let p = scan b (jd +. (float i *. stride)) in
        sum := !sum +. (p.longitude +. p.latitude +. p.distance +. p.longitude_speed)
      done
    done;
    Printf.printf "%.10g %.17g\n" ((Unix.gettimeofday () -. start) *. 1000.) !sum
  end
  else
    In_channel.input_lines stdin
    |> List.iter (fun line ->
        match String.split_on_char ' ' line with
        | [ body; jd ] ->
            let p = scan (int_of_string body) (float_of_string jd) in
            Printf.printf "%.15g %.15g %.15g %.15g\n" p.longitude p.latitude p.distance
              p.longitude_speed
        | _ -> invalid_arg line)
