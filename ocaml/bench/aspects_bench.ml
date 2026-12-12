open Celestine.Aspects

let sites =
  Array.init 32 (fun epoch ->
      Array.init 21 (fun i ->
          {
            name = string_of_int i;
            longitude =
              mod_float (float ((i * 137) + (epoch * (i + 3))) +. (0.37 *. float (i * i))) 360.;
            speed = Some (float (i mod 5) -. 2.);
          }))

let rings = Array.map (within default) sites
let sum a = Array.fold_left (fun s (e : aspect) -> s +. e.deviation +. float e.strength) 0. a
let count a = Array.fold_left (fun s p -> s + Array.length p.aspects) 0 a |> float

let run mode i =
  let j = i land 31 in
  match mode with
  | "pairs" -> sum (within default sites.(j))
  | "patterns" -> count (patterns rings.(j))
  | _ ->
      let a = within default sites.(j) in
      sum a +. count (patterns a)

let () =
  try
    while true do
      Scanf.sscanf (read_line ()) "%s %d" (fun mode n ->
          let start = Unix.gettimeofday () and s = ref 0. in
          for i = 0 to n - 1 do
            s := !s +. run mode i
          done;
          Printf.printf "%.10f %.15g\n%!" ((Unix.gettimeofday () -. start) *. 1000.) !s)
    done
  with End_of_file -> ()
