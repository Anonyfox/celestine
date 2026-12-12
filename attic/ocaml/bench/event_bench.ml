open Celestine

let start = Time.tt_of_jd 2460310.5
let stop = Time.tt_of_jd 2460490.5

let queries =
  List.concat_map
    (fun body ->
      List.concat_map
        (fun longitude ->
          List.map
            (fun angle -> Events.{ body; target_point = Fixed longitude; angle; orb = 2. })
            [ 0.; 90.; 180. ])
        [ 15.; 95.; 220.; 345. ])
    [ `Mercury; `Mars; `Saturn ]
  |> Array.of_list

let berlin =
  lazy
    (Celestine_zoneinfo.of_tzif
       (In_channel.with_open_bin "ocaml/test/zoneinfo/Europe/Berlin" In_channel.input_all))

let run = function
  | "civil" | "civil-pinned" ->
      int_of_float
        (Time.local_day_to_ut ~offset_at:(Lazy.force berlin) ~year:2026 ~month:3 ~day:29).hours
  | "ascendant" ->
      Array.length
        (Events.ascendant_signs ~latitude:52.52 ~longitude:13.405 start
           (Time.tt_of_jd 2460311.5))
  | "signs" ->
      Events.signs_during start (Time.tt_of_jd 2460340.5)
      |> Array.fold_left (fun n (r : Events.sign_report) -> n + Array.length r.ingresses) 0
  | ("void30" | "void365") as mode ->
      Array.length
        (Events.void_of_course_moon start
           (Time.tt_of_jd (if mode = "void30" then 2460340.5 else 2460675.5)))
  | "calendar" ->
      Events.aspect_passes queries start stop
      |> Array.fold_left (fun n (p : Events.pass) -> n + Array.length p.exact) 0
  | "moving" ->
      Array.length
        (Events.aspect_times
           { (queries.(0)) with body = `Moon; target_point = Body `Sun; angle = 90. }
           start stop)
  | "station" -> Array.length (Events.stations `Mercury start stop)
  | _ -> invalid_arg "unknown workload"

let () =
  try
    while true do
      match String.split_on_char ' ' (read_line ()) with
      | [ mode; n ] ->
          let count = ref 0 and t = Unix.gettimeofday () in
          for _ = 1 to int_of_string n do
            count := !count + run mode
          done;
          Printf.printf "%.10f %d\n%!" ((Unix.gettimeofday () -. t) *. 1000.) !count
      | _ -> invalid_arg "expected workload count"
    done
  with End_of_file -> ()
