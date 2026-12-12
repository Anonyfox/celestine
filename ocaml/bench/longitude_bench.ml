open Celestine

let run mode =
  let a = Time.tt_of_jd 2460310.5 in
  let body, days, targets =
    match mode with
    | "sun" -> (`Sun, 3652.5, [| 0. |])
    | "ingresses" -> (`Sun, 365.25, Array.init 12 (fun i -> float i *. 30.))
    | "empty" -> (`TrueNorthNode, 180., [| 180. |])
    | "reversals" -> (`TrueNorthNode, 3652.5, [| 0.; 15.; 180. |])
    | _ -> invalid_arg mode
  in
  let b = Time.tt_of_jd (Time.jd_of_tt a +. days) in
  fun () -> Events.crossings body targets a b

let () =
  try
    while true do
      match String.split_on_char ' ' (read_line ()) with
      | [ mode; n ] ->
          let f = run mode and count = ref 0 in
          let t = Unix.gettimeofday () in
          for _ = 1 to int_of_string n do
            count := !count + Array.length (f ())
          done;
          Printf.printf "%.10f %d\n%!" (Unix.gettimeofday () -. t) !count
      | _ -> invalid_arg "expected workload and iterations"
    done
  with End_of_file -> ()
