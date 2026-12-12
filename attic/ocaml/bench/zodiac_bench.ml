open Celestine

let dates = Array.init 4096 (fun i -> float ((i * 3571 mod 65536) - 32768) /. 32.)

let () =
  try
    while true do
      let n = int_of_string (read_line ()) in
      let sum = ref 0 in
      let start = Unix.gettimeofday () in
      for i = 0 to n - 1 do
        let p = Zodiac.position dates.(i land 4095) in
        let len = String.length p.formatted in
        sum :=
          !sum + p.sign + p.second + len - 1
          + Char.code p.formatted.[0]
          + Char.code p.formatted.[len - 1]
      done;
      (* Every native formatted string has exactly one two-byte degree glyph. *)
      Printf.printf "%.10g %d\n%!" ((Unix.gettimeofday () -. start) *. 1e9 /. float n) !sum
    done
  with End_of_file -> ()
