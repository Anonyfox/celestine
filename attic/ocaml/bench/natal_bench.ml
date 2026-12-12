open Celestine

let birth year month day hour minute second timezone latitude longitude =
  Natal.
    {
      calendar = Time.{ year; month; day; hour; minute; second };
      timezone;
      latitude;
      longitude;
    }

let births =
  let first = if Array.mem "--historical" Sys.argv then 1816 else 1950 in
  Array.init 64 (fun i ->
      birth (first + i)
        (1 + (i mod 12))
        (1 + (i mod 28))
        (float (i mod 24))
        17. 23. 0.
        (float ((i * 37 mod 121) - 60))
        (float ((i * 67 mod 341) - 170)))

let () =
  try
    while true do
      let line = read_line () in
      if String.starts_with ~prefix:"ref " line then
        Scanf.sscanf line "ref %d %d %d %f %f %f %f %f %f %f" (fun y m d h mi s tz lat lon dt ->
            let c = Natal.calculate ~delta_t_seconds:dt (birth y m d h mi s tz lat lon) in
            let out = Printf.printf "%.17g " in
            out (Time.jd_of_ut c.instant.ut);
            Array.iter
              (fun (p : Natal.planet) ->
                out p.position.longitude;
                out p.position.latitude;
                out p.position.longitude_speed)
              c.planets;
            Array.iter out c.division.cusps;
            print_newline ())
      else
        let n = int_of_string line in
        let sum = ref 0. and start = Unix.gettimeofday () in
        for i = 0 to n - 1 do
          let c = Natal.calculate births.(i land 63) in
          sum :=
            !sum +. c.planets.(0).position.longitude
            +. float (Array.length c.aspects + Array.length c.patterns)
        done;
        Printf.printf "%.10g %.15g\n%!" ((Unix.gettimeofday () -. start) *. 1e6 /. float n) !sum
    done
  with End_of_file -> ()
