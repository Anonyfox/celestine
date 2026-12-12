type calendar = {
  year : int;
  month : int;
  day : int;
  hour : float;
  minute : float;
  second : float;
}

let is_leap_year y = y mod 4 = 0 && (y mod 100 <> 0 || y mod 400 = 0)

open Calendar_tables

let month_length year month =
  if month = 2 && is_leap_year year then 29 else Array.unsafe_get month_lengths month

let days_in_month year month = if month >= 1 && month <= 12 then month_length year month else 0
(* TimeArithmetic.valid_day_fast: every legal month contains days 1 through 28. *)
let is_valid_date y m d = m >= 1 && m <= 12 && d >= 1 && (d <= 28 || d <= month_length y m)
let is_valid_time h m s = h >= 0. && h < 24. && m >= 0. && m < 60. && s >= 0. && s < 60.
let month_name m = if m >= 1 && m <= 12 then Array.unsafe_get names m else ""

(* Immutable messages for the whole-hour offsets just outside the civil range. *)
let zone_prefix = "Unusual timezone offset: "
let zone_suffix = " (expected -12 to +14)"
let west_boundary_error = zone_prefix ^ "-13" ^ zone_suffix
let east_boundary_error = zone_prefix ^ "15" ^ zone_suffix

(* Only failing fields cross the formatting boundary. The receiver can use
   native number formatting and collect the messages in reporting order. *)
let iter_fields ~integer ~decimal ~offset ~text target year month day hour minute second
    timezone =
  if not (month >= 1 && month <= 12) then
    integer target "Month must be between 1 and 12, got " month [@u]
  else if day < 1 then integer target "Day must be at least 1, got " day [@u]
  else if day > 28 && day > month_length year month then
    integer target
      ("Invalid day: " ^ Array.unsafe_get names month ^ " " ^ string_of_int day
     ^ " doesn't exist in ")
      year [@u];
  if not (hour >= 0. && hour < 24.) then
    decimal target "Hour must be between 0 and 23, got " hour [@u];
  if not (minute >= 0. && minute < 60.) then
    decimal target "Minute must be between 0 and 59, got " minute [@u];
  if not (second >= 0. && second < 60.) then
    decimal target "Second must be between 0 and 59, got " second [@u];
  if not (timezone >= -12. && timezone <= 14.) then
    if timezone = 15. then text target east_boundary_error [@u]
    else if timezone = -13. then text target west_boundary_error [@u]
    else offset target zone_prefix timezone zone_suffix [@u]

let iter_errors ~integer ~decimal ~offset target timezone date =
  iter_fields ~integer ~decimal ~offset
    ~text:(fun[@u] out _ -> (offset out zone_prefix timezone zone_suffix [@u]))
    target date.year date.month date.day date.hour date.minute date.second timezone
