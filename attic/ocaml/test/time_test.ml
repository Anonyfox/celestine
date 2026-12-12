let () =
  List.iter
    (fun (jd, centuries) ->
      assert (Celestine.Time.to_julian_centuries jd = centuries);
      assert (Celestine.Time.from_julian_centuries centuries = jd))
    [ (2451545., 0.); (2415020., -1.); (2488070., 1.); (2469807.5, 0.5) ]

let () =
  let open Celestine.Time in
  let date = { year = 2000; month = 1; day = 1; hour = 12.; minute = 0.; second = 0. } in
  assert (jd_of_ut (to_julian_date date) = 2451545.);
  assert (from_julian_date (to_julian_date date) = date);
  assert (jd_of_ut (to_julian_date ~timezone:5.5 { date with hour = 89.5 }) = 2451548.);
  assert (
    abs_float (greenwich_mean_sidereal_time (to_julian_date date) -. 280.460618375) < 1e-12);
  let near_epoch = julian_date ~year:(-4712) ~month:1 ~day:1 ~hour:12. ~second:1e-9 () in
  assert (abs_float ((jd_of_ut near_epoch *. 86400.) -. 1e-9) < 1e-24);
  for quarter = -8000 to 12000 do
    let ut = ut_of_jd (2451545. +. (((float quarter /. 4.) -. 2000.) *. 365.25)) in
    assert (abs_float (jd_of_ut (to_ut (to_tt ut)) -. jd_of_ut ut) < 1e-9)
  done

let () =
  let open Celestine.Time in
  let date = { year = 2000; month = 1; day = 1; hour = 0.; minute = 0.; second = 0. } in
  List.iter
    (fun (date, timezone, error) ->
      let result = validate_calendar_date_time ~timezone date in
      assert ((not result.valid) && result.errors = [| error |]))
    [
      ({ date with hour = nan }, 0., "Hour must be between 0 and 23, got NaN");
      ({ date with minute = nan }, 0., "Minute must be between 0 and 59, got NaN");
      ({ date with second = nan }, 0., "Second must be between 0 and 59, got NaN");
      (date, nan, "Unusual timezone offset: NaN (expected -12 to +14)");
      ( { date with month = max_int },
        0.,
        "Month must be between 1 and 12, got " ^ string_of_int max_int );
    ]

let () =
  let open Celestine.Time in
  let date =
    { year = 1900; month = 2; day = 29; hour = -1.; minute = 60.; second = infinity }
  in
  let result = validate_calendar_date_time ~timezone:neg_infinity date in
  assert (not result.valid);
  assert (
    result.errors
    = [|
        "Invalid day: February 29 doesn't exist in 1900";
        "Hour must be between 0 and 23, got -1";
        "Minute must be between 0 and 59, got 60";
        "Second must be between 0 and 59, got Infinity";
        "Unusual timezone offset: -Infinity (expected -12 to +14)";
      |])

(* Derive each month's length from the interval between civil month starts.
   This checks validation against the independent Julian date conversion. *)
let () =
  let open Celestine.Time in
  let accepted = ref 0 in
  for year = 1600 to 1999 do
    for month = 1 to 12 do
      let start y m = jd_of_ut (julian_date ~year:y ~month:m ~day:1 ()) in
      let following = if month = 12 then start (year + 1) 1 else start year (month + 1) in
      let last = int_of_float (following -. start year month) in
      for day = 0 to 32 do
        let date = { year; month; day; hour = 0.; minute = 0.; second = 0. } in
        let valid = (validate_calendar_date_time date).valid in
        assert (valid = (day >= 1 && day <= last));
        if valid then incr accepted
      done
    done
  done;
  assert (!accepted = 146097)

let () =
  let open Celestine.Time in
  let date = { year = 2000; month = 1; day = 1; hour = 0.; minute = 0.; second = 0. } in
  let check_month month =
    let result = validate_calendar_date_time { date with month } in
    assert (result.errors = [| "Month must be between 1 and 12, got " ^ string_of_int month |])
  in
  List.iter check_month [ min_int; min_int + 1; max_int - 1; max_int; 0; 13 ];
  let rec powers n =
    List.iter check_month [ -n - 1; -n; 1 - n ];
    if n > 12 then List.iter check_month [ n - 1; n; n + 1 ];
    if n <= max_int / 10 then powers (n * 10)
  in
  powers 10;
  List.iter
    (fun (timezone, message) ->
      assert ((validate_calendar_date_time ~timezone date).errors = [| message |]))
    [
      (-13., "Unusual timezone offset: -13 (expected -12 to +14)");
      (15., "Unusual timezone offset: 15 (expected -12 to +14)");
      (15.5, "Unusual timezone offset: 15.5 (expected -12 to +14)");
      ( Float.next_after 15. infinity,
        "Unusual timezone offset: 15.000000000000002 (expected -12 to +14)" );
      (1e23, "Unusual timezone offset: 1e+23 (expected -12 to +14)");
    ]
