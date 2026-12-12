open Celestine

(* Each trial returns the full result count and consumes symbolic event epochs.
   The JS driver checks counts across implementations and TT sums across backends. *)
let station_window =
  lazy
    (Events.retrograde_periods `Mercury (Time.tt_of_jd 2460340.) (Time.tt_of_jd 2460500.)).(0)

let trial key =
  if key = "retrograde-period" || key = "retrograde-body" then
    let tt = Time.tt_of_jd 2460414.5 in
    let r =
      if key = "retrograde-period" then
        Events.retrograde_progress (Lazy.force station_window) tt
      else Option.get (Events.retrograde_progress_at `Mercury tt)
    in
    (1, r.percent_done)
  else
    let jd = if key = "returns-1990" then 2447893.5 else 2451545. in
    let birth = Time.ut_of_jd jd in
    let m, body, years =
      match key with
      | "returns-1990" | "returns-2000" | "moon-ingresses" | "moon-phases" ->
          (`Secondary, `Moon, 85.)
      | "moving-sextile" -> (`Secondary, `Mercury, 90.)
      | "tertiary-phases" -> (`Tertiary, `Moon, 8.)
      | "mercury-ingresses" -> (`Minor, `Mercury, 8.)
      | "solar-arc-ingresses" -> (`SolarArc, `Mars, 85.)
      | _ -> invalid_arg "unknown workload"
    in
    let a = Time.ut_of_jd (jd +. 1.) and b = Time.ut_of_jd (jd +. (years *. 365.25)) in
    let sum xs f =
      (Array.length xs, Array.fold_left (fun sum h -> sum +. (Time.jd_of_tt (f h) -. jd)) 0. xs)
    in
    let natal body = (Ephemeris.get_position body (Time.to_tt birth)).longitude in
    match key with
    | "returns-1990" | "returns-2000" | "moving-sextile" ->
        let target_point, angle =
          if key = "moving-sextile" then (Events.Body `Saturn, 60.)
          else (Events.Fixed (natal body), 0.)
        in
        let q = Events.{ body; target_point; angle; orb = 0. } in
        sum (Events.progressed_aspect_times m birth q a b) (fun (h : Events.progressed_hit) ->
            h.symbolic_tt)
    | "moon-phases" | "tertiary-phases" ->
        sum (Events.progressed_lunar_phases m birth a b)
          (fun (h : Events.progressed_lunar_phase) -> h.symbolic_tt)
    | _ ->
        sum (Events.progressed_ingresses m birth body a b)
          (fun (h : Events.progressed_ingress) -> h.symbolic_tt)

let () =
  try
    while true do
      match String.split_on_char ' ' (read_line ()) with
      | [ key; batches ] ->
          let n = ref 0 and checksum = ref 0. and start = Unix.gettimeofday () in
          for _ = 1 to int_of_string batches do
            let length, sum = trial key in
            n := !n + length;
            checksum := !checksum +. sum
          done;
          Printf.printf "%.10f %d %.14f\n%!"
            ((Unix.gettimeofday () -. start) *. 1000.)
            !n !checksum
      | _ -> invalid_arg "expected workload count"
    done
  with End_of_file -> ()
