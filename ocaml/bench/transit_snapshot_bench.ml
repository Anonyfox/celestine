open Celestine

let natal =
  Natal.calculate
    {
      calendar = Time.{ year = 2000; month = 1; day = 1; hour = 12.; minute = 0.; second = 0. };
      timezone = 0.;
      latitude = 48.;
      longitude = 2.;
    }

let inspect () =
  for i = 0 to 63 do
    let s = Chart.transits_at natal (Time.tt_of_jd (2459900. +. float_of_int i)) in
    Array.iter
      (fun (p : Chart.transit_placement) ->
        Printf.printf "%d\tP\t%s\t%d\t%.17g\t%.17g\t%.17g\t%.17g\n" i
          (Ephemeris.body_name p.body) p.house p.position.longitude p.position.latitude
          p.position.distance p.position.longitude_speed)
      s.moving;
    Array.iter
      (fun (a : Aspects.aspect) ->
        Printf.printf "%d\tA\t%s\t%s\t%s\t%.17g\t%.17g\t%d\t%s\t%b\n" i a.body1 a.body2 a.kind
          a.deviation a.orb a.strength
          (match a.applying with None -> "null" | Some b -> string_of_bool b)
          a.out_of_sign)
      s.aspects
  done

let () =
  if Array.mem "--inspect" Sys.argv then inspect ()
  else
    try
      while true do
        let n = int_of_string (read_line ()) in
        let checksum = ref 0. and start = Unix.gettimeofday () in
        for i = 0 to n - 1 do
          let s =
            Chart.transits_at natal (Time.tt_of_jd (2459900. +. float_of_int (i land 63)))
          in
          checksum :=
            !checksum +. s.moving.(0).position.longitude +. float_of_int s.moving.(0).house
            +. float_of_int (Array.length s.aspects)
        done;
        Printf.printf "%.10g %.15g\n%!"
          ((Unix.gettimeofday () -. start) *. 1e6 /. float_of_int n)
          !checksum
      done
    with End_of_file -> ()
