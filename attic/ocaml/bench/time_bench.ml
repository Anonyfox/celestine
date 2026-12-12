open Celestine.Time

let dates =
  Array.init 1024 (fun i ->
      {
        year = 1800 + (i mod 227);
        month = 1 + (i mod 12);
        day = 1 + (i mod 28);
        hour = float (i mod 24);
        minute = float (i mod 60);
        second = float (i mod 590) /. 10.;
      })

let rotations = Array.init 1024 (fun i -> float (i - 512) *. 0.6875)

let ut = Array.map to_julian_date dates
let tt = Array.map to_tt ut
let historical_tt = Array.init 1024 (fun i -> tt_of_jd (2451545. +. float (-4000 + 4*i) *. 365.25))

let sample f count =
  let total = ref 0. in
  let start = Sys.time () in
  for i = 0 to count - 1 do
    total := !total +. f (i land 1023)
  done;
  let elapsed = Sys.time () -. start in
  if not (Float.is_finite (Sys.opaque_identity !total)) then failwith "invalid result";
  elapsed

let run (name, f) =
  let rec calibrate n = if sample f n < 0.020 then calibrate (n * 2) else n in
  let n = calibrate 16384 in
  let times = Array.init 11 (fun _ -> sample f n *. 1e9 /. float n) in
  Array.sort Float.compare times;
  Printf.printf "%-18s %.2f ns/op\n%!" name times.(5)

let zone_bytes = lazy (In_channel.with_open_bin "ocaml/test/zoneinfo/Europe/Berlin" In_channel.input_all)
let berlin = lazy (Celestine_zoneinfo.of_tzif (Lazy.force zone_bytes))

let () =
  List.iter (fun ((name, _) as bench) ->
      if Array.length Sys.argv = 1 || Array.mem name Sys.argv then run bench)
    [
      ("normalizeNear", fun i -> normalize_angle rotations.(i));
      ("normalizeDistant", fun i -> normalize_angle (rotations.(i) *. 5000.));
      ("midnightGap", fun i ->
        let offset t = if t < float (-i) then 0. else 3600. in
        (local_day_to_ut ~offset_at:offset ~year:1970 ~month:1 ~day:1).hours);
      ("tzifDecode", fun _ -> Celestine_zoneinfo.of_tzif (Lazy.force zone_bytes) 1000000000.);
      ("tzifLookup", fun i -> (Lazy.force berlin) (1736200000. +. float i));
      ("calendar", fun i -> jd_of_ut (to_julian_date dates.(i)));
      ("inverseCalendar", fun i -> (from_julian_date ut.(i)).second);
      ("sidereal", fun i -> greenwich_mean_sidereal_time ut.(i));
      ("deltaT", fun i -> delta_t_at ut.(i));
      ("toTT", fun i -> jd_of_tt (to_tt ut.(i)));
      ("toUT", fun i -> jd_of_ut (to_ut tt.(i)));
      ("historicalToUT", fun i -> jd_of_ut (to_ut historical_tt.(i)));
      ("validation", fun i -> if (validate_calendar_date_time dates.(i)).valid then 1. else 0.);
    ]
