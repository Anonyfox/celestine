(* Batch input from the JS harness so both compilers see identical fixture epochs. *)
let () =
  if Array.to_list Sys.argv = [ Sys.argv.(0); "hourDiagnostic" ] then
    In_channel.input_lines stdin
    |> List.iter (fun line ->
        let open Celestine.Time in
        let date =
          {
            year = 2000;
            month = 1;
            day = 1;
            hour = float_of_string line;
            minute = 0.;
            second = 0.;
          }
        in
        let result = validate_calendar_date_time date in
        print_endline (if result.valid then "valid" else result.errors.(0)))
  else if Array.to_list Sys.argv = [ Sys.argv.(0); "format" ] then
    In_channel.input_lines stdin |> List.iter (fun line ->
      let x = float_of_string line in
      print_endline (Celestine.Time.format_julian_date x);
      print_endline (Celestine.Time.format_sidereal_time x))
  else if Array.to_list Sys.argv = [ Sys.argv.(0); "calendarClock" ] then
    In_channel.input_lines stdin |> List.iter (fun line ->
      Scanf.sscanf line "%f %d %f %f %f %f" (fun jd year hour minute second timezone ->
        let open Celestine.Time in
        let date = from_julian_date (ut_of_jd jd) in
        let encoded = to_julian_date ~timezone { year; month = 1; day = 1; hour; minute; second } in
        Printf.printf "%d %d %d %.17g %.17g %.17g %.17g\n" date.year date.month date.day
          date.hour date.minute date.second (jd_of_ut encoded)))
  else if Array.to_list Sys.argv = [ Sys.argv.(0); "scales" ] then
    In_channel.input_lines stdin |> List.iter (fun line ->
      let open Celestine.Time in
      let jd = float_of_string line in
      let ut = ut_of_jd jd and tt = tt_of_jd jd in
      Printf.printf "%.17g %.17g %.17g %.17g %.17g\n" (delta_t_at ut)
        (jd_of_tt (to_tt ut)) (jd_of_ut (to_ut tt))
        (jd_of_ut (to_ut (to_tt ut))) (jd_of_tt (to_tt (to_ut tt))))
  else if Array.to_list Sys.argv = [ Sys.argv.(0); "calendarNoon" ] then
    In_channel.input_lines stdin
    |> List.iter (fun line ->
        Scanf.sscanf line "%d %d %d %f" (fun year month day expected ->
            let open Celestine.Time in
            let jd = julian_date ~year ~month ~day ~hour:12. () in
            let date = from_julian_date jd in
            if jd_of_ut jd <> expected || date.year <> year || date.month <> month
               || date.day <> day || date.hour <> 12.
            then failwith ("calendar mismatch: " ^ line)))
  else
    let measure =
      match Array.to_list Sys.argv with
      | [ _; "deltaT" ] -> Celestine.Time.delta_t_at
      | [ _; "gmst" ] -> Celestine.Time.greenwich_mean_sidereal_time
      | _ -> invalid_arg "expected deltaT or gmst"
    in
    try
      while true do
        let jd = float_of_string (read_line ()) in
        let ut = Celestine.Time.ut_of_jd jd in
        Printf.printf "%.17g\n" (measure ut)
      done
    with End_of_file -> ()
