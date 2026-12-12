open Celestine

let () =
  try
    while true do
      let n = read_int () in
      let start = Unix.gettimeofday () and count = ref 0 in
      for i = 0 to n - 1 do
        let a = 2451545. +. float (i mod 30) in
        count :=
          !count
          + Array.length
              (Events.stations `Mercury (Time.tt_of_jd a) (Time.tt_of_jd (a +. 180.)))
      done;
      Printf.printf "%.10f %d\n%!" ((Unix.gettimeofday () -. start) *. 1000.) !count
    done
  with End_of_file -> ()
