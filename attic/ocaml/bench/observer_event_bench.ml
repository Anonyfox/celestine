open Celestine

let start = Time.tt_of_jd 2460310.5
let site = Ephemeris.Frames.{ latitude = 51.4779; longitude = -0.0015; elevation = 46. }

let sample body horizon days runs =
  let stop = Time.tt_of_jd (Time.jd_of_tt start +. float_of_int days) in
  let body = match body with "Sun" -> `Sun | "Moon" -> `Moon | _ -> invalid_arg body in
  let score events =
    ( Array.length events,
      Array.fold_left
        (fun sum (event : _ Events.horizon_event) ->
          sum +. (Time.jd_of_tt event.jd -. Time.jd_of_tt start))
        0. events )
  in
  let query =
    match horizon with
    | "meridian" -> fun () -> score (Events.meridian_passages body site start stop)
    | name ->
        let level =
          match name with
          | "sunrise" -> `Sunrise
          | "moonrise" -> `Moonrise
          | "civil" -> `Civil
          | _ -> invalid_arg name
        in
        fun () -> score (Events.altitude_crossings body site start stop level).events
  in
  let count = ref 0 and checksum = ref 0. in
  let before = Unix.gettimeofday () in
  for _ = 1 to runs do
    let n, sum = query () in
    count := !count + n;
    checksum := !checksum +. sum
  done;
  let elapsed = (Unix.gettimeofday () -. before) *. 1000. in
  Printf.printf "%.10g %d %.17g\n%!" elapsed (!count / runs) (!checksum /. float_of_int runs)

let () =
  try
    while true do
      match String.split_on_char ' ' (read_line ()) with
      | [ body; horizon; days; runs ] ->
          sample body horizon (int_of_string days) (int_of_string runs)
      | _ -> invalid_arg "expected body horizon days runs"
    done
  with End_of_file -> ()
