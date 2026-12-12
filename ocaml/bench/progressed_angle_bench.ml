open Celestine

let run workload =
  let birth = Time.ut_of_jd 2451545. in
  let solar = workload = "solar" in
  let policy = if solar then `solar_arc else `symbolic_time in
  let stop = Time.ut_of_jd (2451545. +. (365.25 *. if solar then 85. else 1.05)) in
  let sum xs f =
    (Array.length xs, Array.fold_left (fun s p -> s +. (Time.jd_of_ut (f p) -. 2451545.)) 0. xs)
  in
  if workload = "aspect" then
    sum
      (Events.progressed_angle_aspects `Secondary birth policy `ascendant ~latitude:78.
         ~longitude:18. ~natal:165. ~angle:15. birth stop) (fun (p : Events.progressed_hit) ->
        p.target_ut)
  else
    sum
      (Events.progressed_angle_ingresses `Secondary birth policy
         (if workload = "meridian" then `midheaven else `ascendant)
         ~latitude:78. ~longitude:18. birth stop)
      (fun (p : Events.progressed_ingress) -> p.target_ut)

let fixture m policy axis lat lon birth start stop aspect =
  let m =
    match m with
    | "Secondary" -> `Secondary
    | "Minor" -> `Minor
    | "Tertiary" -> `Tertiary
    | "SolarArc" -> `SolarArc
    | _ -> invalid_arg "method"
  in
  let axis =
    match axis with
    | "ascendant" -> `ascendant
    | "midheaven" -> `midheaven
    | "descendant" -> `descendant
    | "imumCoeli" -> `imumCoeli
    | _ -> invalid_arg "axis"
  in
  let policy =
    match policy with
    | "solar-arc" -> `solar_arc
    | "symbolic-time" -> `symbolic_time
    | _ -> invalid_arg "policy"
  in
  let latitude = float_of_string lat and longitude = float_of_string lon in
  let ut x = Time.ut_of_jd (float_of_string x) in
  let print target symbolic retro sign =
    Printf.printf "%.17g %.17g %d %d " (Time.jd_of_ut target) (Time.jd_of_tt symbolic)
      (Bool.to_int retro) sign
  in
  (match aspect with
  | [] ->
      Events.progressed_angle_ingresses m (ut birth) policy axis ~latitude ~longitude (ut start)
        (ut stop)
      |> Array.iter (fun (p : Events.progressed_ingress) ->
          print p.target_ut p.symbolic_tt p.retrograde p.sign)
  | [ natal; angle ] ->
      Events.progressed_angle_aspects m (ut birth) policy axis ~latitude ~longitude
        ~natal:(float_of_string natal) ~angle:(float_of_string angle) (ut start) (ut stop)
      |> Array.iter (fun (p : Events.progressed_hit) ->
          print p.target_ut p.symbolic_tt p.retrograde (-1))
  | _ -> invalid_arg "fixture");
  print_newline ()

let () =
  try
    while true do
      match String.split_on_char ' ' (read_line ()) with
      | "fixture" :: m :: policy :: axis :: lat :: lon :: birth :: start :: stop :: aspect ->
          fixture m policy axis lat lon birth start stop aspect
      | [ key; batches ] ->
          let n = int_of_string batches and count = ref 0 and checksum = ref 0. in
          let start = Unix.gettimeofday () in
          for _ = 1 to n do
            let len, s = run key in
            count := !count + len;
            checksum := !checksum +. s
          done;
          Printf.printf "%.10f %d %.14f\n%!"
            ((Unix.gettimeofday () -. start) *. 1000.)
            !count !checksum
      | _ -> invalid_arg "expected workload count"
    done
  with End_of_file -> ()
