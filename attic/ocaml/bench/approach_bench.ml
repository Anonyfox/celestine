open Celestine

let site = Ephemeris.Frames.{ latitude = 51.4779; longitude = -0.0015; elevation = 0. }
let start = Time.tt_of_jd 2459921.5

let run query days =
  let stop = Time.tt_of_jd (Time.jd_of_tt start +. float days) in
  match query with
  | "giants" ->
      let start = Time.tt_of_jd 2444574.5005924073 in
      let stop = Time.tt_of_jd (Time.jd_of_tt start +. float days) in
      Array.length (Events.closest_approaches `Jupiter `Saturn start stop)
  | "local" -> Array.length (Events.closest_approaches ~observer:site `Moon `Mars start stop)
  | "geo" -> Array.length (Events.closest_approaches `Moon `Mars start stop)
  | "contacts" -> Array.length (Events.lunar_occultations `Mars site start stop)
  | _ -> invalid_arg query

let () =
  try
    while true do
      match String.split_on_char ' ' (read_line ()) with
      | [ query; days; repeats ] ->
          let days = int_of_string days and repeats = int_of_string repeats in
          let count = ref 0 and t = Unix.gettimeofday () in
          for _ = 1 to repeats do
            count := !count + run query days
          done;
          Printf.printf "%.10g %d\n%!"
            ((Unix.gettimeofday () -. t) *. 1000. /. float repeats)
            (!count / repeats)
      | _ -> invalid_arg "expected query days repeats"
    done
  with End_of_file -> ()
