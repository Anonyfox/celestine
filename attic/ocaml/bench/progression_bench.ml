open Celestine

let bodies = Progressions.default_bodies ()

let method_of_string = function
  | "Minor" -> `Minor
  | "Tertiary" -> `Tertiary
  | "SolarArc" -> `SolarArc
  | "Secondary" -> `Secondary
  | _ -> invalid_arg "method"

let chart m a b lat lon convention =
  Progressions.chart ~angle_method:convention ~system:`placidus ~latitude:lat ~longitude:lon m a
    b bodies

let () =
  try
    while true do
      match String.split_on_char ' ' (read_line ()) with
      | [ "fixture"; m; a; b; lat; lon; mode ] ->
          let c =
            chart (method_of_string m)
              (Time.ut_of_jd (float_of_string a))
              (Time.ut_of_jd (float_of_string b))
              (float_of_string lat) (float_of_string lon)
              (if mode = "solar-arc" then `solar_arc else `symbolic_time)
          in
          Printf.printf "%.17g %.17g %.17g" (Time.jd_of_ut c.symbolic_ut) c.angles.ascendant
            c.angles.midheaven;
          Array.iter
            (fun (p : Progressions.chart_planet) -> Printf.printf " %.17g" p.position.longitude)
            c.planets;
          Array.iter
            (fun (p : Progressions.chart_planet) ->
              Printf.printf " %.17g" p.position.degrees_per_symbolic_day)
            c.planets;
          print_newline ()
      | [ m; n; mode ] ->
          let n = int_of_string n
          and m = method_of_string m
          and birth = Time.ut_of_jd 2451545. in
          let targets =
            Array.init 64 (fun i ->
                Time.julian_date ~year:(2001 + i) ~month:1 ~day:1 ~hour:12. ())
          in
          let selected = Array.sub bodies 0 7 in
          let compute =
            if mode = "prepared" then
              Progressions.prepare ~angle_method:`solar_arc ~system:`placidus ~latitude:48.
                ~longitude:10. m birth selected
            else fun target ->
              Progressions.chart ~angle_method:`solar_arc ~system:`placidus ~latitude:48.
                ~longitude:10. m birth target selected
          in
          let sum = ref 0. and t = Unix.gettimeofday () in
          for i = 0 to n - 1 do
            let c = compute targets.(i land 63) in
            sum := !sum +. c.planets.(1).position.longitude
          done;
          Printf.printf "%.9f %.17g\n%!" ((Unix.gettimeofday () -. t) *. 1e6 /. float n) !sum
      | _ -> invalid_arg "command"
    done
  with End_of_file -> ()
