open Celestine

(* Integration driver. File selection and IO stay outside the pure timezone adapter. *)
let () =
  try
    while true do
      match String.split_on_char ' ' (read_line ()) with
      | [ "day"; path; y; m; d ] -> (
          let offset_at =
            Celestine_zoneinfo.of_tzif (In_channel.with_open_bin path In_channel.input_all)
          in
          try
            let r =
              Time.local_day_to_ut ~offset_at ~year:(int_of_string y) ~month:(int_of_string m)
                ~day:(int_of_string d)
            in
            Printf.printf "%.17g %.17g %.17g %.17g\n" (Time.jd_of_ut r.start_jd)
              (Time.jd_of_ut r.end_jd) r.start_offset r.end_offset
          with Invalid_argument e -> print_endline e)
      | [ "offset"; path; second ] ->
          (try
             let at = Celestine_zoneinfo.of_tzif (In_channel.with_open_bin path In_channel.input_all) in
             Printf.printf "%.17g\n" (at (float_of_string second))
           with Invalid_argument _ -> print_endline "invalid")
      | [ "asc"; a; b; lat; lon ] ->
          Events.ascendant_signs ~latitude:(float_of_string lat)
            ~longitude:(float_of_string lon)
            (Time.tt_of_jd (float_of_string a))
            (Time.tt_of_jd (float_of_string b))
          |> Array.iter (fun (s : Events.sign_span) ->
              Printf.printf "%d %.17g %.17g\n" s.sign (Time.jd_of_tt s.start)
                (Time.jd_of_tt s.finish))
      | [ "void"; a; b ] ->
          Events.void_of_course_moon
            (Time.tt_of_jd (float_of_string a))
            (Time.tt_of_jd (float_of_string b))
          |> Array.iter (fun (s : Events.void_period) ->
              Printf.printf "%d %.17g %.17g\n" s.sign (Time.jd_of_tt s.start)
                (Time.jd_of_tt s.finish))
      | _ -> invalid_arg "unknown interval query"
    done
  with End_of_file -> ()
