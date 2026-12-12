open Celestine

let params i =
  let j = i mod 32 in
  ( Time.ut_of_jd (2451545. +. (float j *. 17.25)),
    float ((j * 37 mod 121) - 60),
    float ((j * 67 mod 341) - 170) )

let sites = Array.init 32 params

let frame i =
  let ut, latitude, longitude = sites.(i mod 32) in
  Houses.at_ut ~latitude ~longitude ut

let divisions = Array.init 32 (fun i -> Houses.divide (frame i) `placidus)

let bodies =
  [|
    `Sun;
    `Moon;
    `Mercury;
    `Venus;
    `Mars;
    `Jupiter;
    `Saturn;
    `Uranus;
    `Neptune;
    `Pluto;
    `Chiron;
    `Ceres;
    `Pallas;
    `Juno;
    `Vesta;
    `NorthNode;
    `SouthNode;
    `TrueNorthNode;
    `TrueSouthNode;
    `Lilith;
    `TrueLilith;
  |]

let positions =
  Array.map
    (fun (ut, _, _) ->
      Array.map
        (fun (p : Ephemeris.position) -> p.longitude)
        (Ephemeris.get_all_positions ~include_speed:false bodies (Time.to_tt ut)))
    sites

let total d = Array.fold_left ( +. ) 0. d.Houses.cusps

let run mode i =
  match mode with
  | "place21" ->
      let d = divisions.(i mod 32) in
      Array.fold_left (fun a p -> a +. float (Houses.house_of d p)) 0. positions.(i mod 32)
  | "all" ->
      let f = frame i in
      Array.fold_left (fun a d -> a +. total d) 0. (Houses.all f)
  | _ -> total (Houses.divide (frame i) `placidus)

let () =
  try
    while true do
      Scanf.sscanf (read_line ()) "%s %d" (fun mode n ->
          let a = Unix.gettimeofday () and sum = ref 0. in
          for i = 0 to n - 1 do
            sum := !sum +. run mode i
          done;
          Printf.printf "%.10f %.15g\n%!" ((Unix.gettimeofday () -. a) *. 1000.) !sum)
    done
  with End_of_file -> ()
