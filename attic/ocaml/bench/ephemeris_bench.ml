open Celestine.Ephemeris

let dates =
  Array.init 512 (fun i -> Celestine.Time.tt_of_jd (2378497. +. (float i *. (146097. /. 511.))))

let minor_dates =
  Array.init 512 (fun i ->
      let d = 0.003 +. (3652.5 *. ((float (i / 2) /. 255.) ** 2.)) in
      Celestine.Time.tt_of_jd (if i land 1 = 0 then 2378497. -. d else 2524594. +. d))

let score p =
  p.longitude +. p.latitude +. p.distance +. p.longitude_speed
  +. if p.is_retrograde then 1. else 0.

let measure ?(epochs = dates) body speed count =
  let one =
    match body with
    | "Sun" -> fun tt -> score (get_sun_position ~include_speed:speed tt)
    | "Mercury" -> fun tt -> score (get_mercury_position ~include_speed:speed tt)
    | "Moon" -> fun tt -> score (get_position ~include_speed:speed `Moon tt)
    | "Venus" -> fun tt -> score (get_position ~include_speed:speed `Venus tt)
    | "Jupiter" -> fun tt -> score (get_position ~include_speed:speed `Jupiter tt)
    | "Saturn" -> fun tt -> score (get_position ~include_speed:speed `Saturn tt)
    | "Mars" -> fun tt -> score (get_position ~include_speed:speed `Mars tt)
    | "Neptune" -> fun tt -> score (get_position ~include_speed:speed `Neptune tt)
    | "Pluto" -> fun tt -> score (get_position ~include_speed:speed `Pluto tt)
    | "Chiron" -> fun tt -> score (get_position ~include_speed:speed `Chiron tt)
    | "Pallas" -> fun tt -> score (get_position ~include_speed:speed `Pallas tt)
    | "Minor" | "Ten" | "Catalog" ->
        let ten =
          [|
            `Sun; `Moon; `Mercury; `Venus; `Mars; `Jupiter; `Saturn; `Uranus; `Neptune; `Pluto;
          |]
        in
        let bodies =
          if body = "Minor" then [| `Chiron; `Ceres; `Pallas; `Juno; `Vesta |]
          else if body = "Ten" then ten
          else
            Array.append ten
              [|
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
        in
        fun tt ->
          Array.fold_left
            (fun sum p -> sum +. score p)
            0.
            (get_all_positions ~include_speed:speed bodies tt)
    | "Pair" ->
        fun tt ->
          let e = at_tt ~include_speed:speed tt in
          score (sun_at e) +. score (mercury_at e)
    | _ -> invalid_arg body
  in
  let sum = ref 0. in
  let start = Unix.gettimeofday () and cpu = Sys.time () in
  for i = 0 to count - 1 do
    sum := !sum +. one epochs.(i land 511)
  done;
  let elapsed = Unix.gettimeofday () -. start and cpu = Sys.time () -. cpu in
  Printf.printf "%.10g %.10g %.17g\n%!" (elapsed *. 1000.) (cpu *. 1000.) !sum

let () =
  try
    while true do
      match String.split_on_char ' ' (read_line ()) with
      | [ (("ColdCatalog" | "ColdTen" | "ColdNeptune") as query); speed ] ->
          let tt = Celestine.Time.tt_of_jd 2451545. in
          let body = String.sub query 4 (String.length query - 4) in
          measure ~epochs:[| tt |] body (bool_of_string speed) 1
      | [ "outside"; body; speed; count ] ->
          measure ~epochs:minor_dates body (bool_of_string speed) (int_of_string count)
      | [ body; speed; count ] -> measure body (bool_of_string speed) (int_of_string count)
      | _ -> invalid_arg "expected body speed count"
    done
  with End_of_file -> ()
