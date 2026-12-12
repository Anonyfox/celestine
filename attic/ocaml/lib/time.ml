module Constants = Time_constants

let j2000 = Constants.j2000_epoch
let days_per_century = Constants.days_per_century
(* TimeArithmetic.century_round_trip specifies the affine conversion. *)
let to_julian_centuries jd = (jd -. j2000) /. days_per_century
let from_julian_centuries centuries = j2000 +. (centuries *. days_per_century)

type ut = float
type tt = float

external ut_of_jd : float -> ut = "%identity"
external tt_of_jd : float -> tt = "%identity"
external jd_of_ut : ut -> float = "%identity"
external jd_of_tt : tt -> float = "%identity"

type calendar = Calendar_validation.calendar = {
  year : int;
  month : int;
  day : int;
  hour : float;
  minute : float;
  second : float;
}

type clock = { hour : float; minute : float; second : float }

let delta_t year month = Delta_t.model (float year +. ((float month -. 0.5) /. 12.))
let delta_t_at ut = Delta_t.model (2000. +. ((ut -. j2000) /. 365.25))
let to_tt ut = ut +. (delta_t_at ut /. 86400.)

let to_ut tt =
  let open Time_knots_data in
  (* Affine.tick_margins and stable_floor certify these two grid cutoffs. *)
  if tt > first_tt && tt <= last_tt then Delta_t.inverse tt
  else
    (* DeltaT.recover_ut, recover_tt and early_exit cover the polynomial eras. *)
    let first = tt -. (delta_t_at tt /. 86400.) in
    let second = tt -. (delta_t_at first /. 86400.) in
    if first = second then second else tt -. (delta_t_at second /. 86400.)

let ut_to_tt ut year month = ut +. (delta_t year month /. 86400.)
let tt_to_ut tt year month = tt -. (delta_t year month /. 86400.)

let time_to_fraction_of_day hour minute second =
  (hour +. (minute /. 60.) +. (second /. 3600.)) /. 24.

(* TimeArithmetic.clock_split and decode_clock specify the signed-minute split. Adding half
   a day first can round a pre-midnight instant into the following date. *)
let clock_of_minutes civil_minute minutes whole =
  let hour = floor (civil_minute /. 60.) in
  let second = (minutes -. whole) *. 60. in
  (* For an infinitesimal negative offset the last second can round to 60. *)
  {
    hour;
    minute = civil_minute -. (hour *. 60.);
    second = (if second >= 60. then 0x1.dffffffffffffp+5 else second);
  }

let fraction_of_day_to_time fraction =
  let minutes = (fraction -. Float.trunc fraction) *. 1440. in
  let whole = floor minutes in
  let civil_minute = if whole < 0. then whole +. 1440. else whole in
  clock_of_minutes civil_minute minutes whole

let to_julian_date ?(timezone = 0.) date =
  let winter = date.month <= 2 in
  (* Subtract in binary64: January of the smallest Melange int must stay
     in the preceding March-based year. *)
  let y = if winter then float date.year -. 1. else float date.year in
  let m = if winter then date.month + 12 else date.month in
  let correction =
    if
      date.year > 1582
      || (date.year = 1582 && (date.month > 10 || (date.month = 10 && date.day >= 15)))
    then
      (* Three of each four century leap days are omitted. *)
      2. +. floor (-0.75 *. floor (y /. 100.))
    else 0.
  in
  (* 1720995 = 4716 * 365.25 - 1524. The year term is exact at noon
     for signed 32-bit years. Add the fraction once. Near
     JD zero the old subtraction discarded most subsecond precision. *)
  let noon =
    floor (365.25 *. y)
    +. floor (30.6001 *. float (m + 1))
    +. float date.day +. correction +. 1720995.
  in
  (* TimeEncoding.encode_seconds bounds this exact order of rounded operations. *)
  noon +. time_to_fraction_of_day (date.hour -. timezone -. 12.) date.minute date.second

let julian_date ?(hour = 0.) ?(minute = 0.) ?(second = 0.) ~year ~month ~day () =
  to_julian_date { year; month; day; hour; minute; second }

let civil_day_shift fraction =
  if fraction >= 0.5 then 1. else if fraction < -0.5 then -1. else 0.

let from_julian_date jd =
  let noon = Float.trunc jd in
  let fraction = jd -. noon in
  let minutes = fraction *. 1440. in
  let whole = floor minutes in
  (* TimeEncoding.decoded_minute_range and decode_seconds cover both midnight edges. *)
  let civil_minute = whole +. 720. in
  let shift = civil_day_shift fraction in
  let z = noon +. shift in
  let a =
    if z < 2299161. then z
    else
      let alpha = floor ((z -. 1867216.25) /. 36524.25) in
      z +. 1. +. alpha -. floor (alpha /. 4.)
  in
  let b = a +. 1524. in
  let c = floor ((b -. 122.1) /. 365.25) in
  let d = floor (365.25 *. c) in
  let e = floor ((b -. d) /. 30.6001) in
  let month = int_of_float e - if e < 14. then 1 else 13 in
  let year = int_of_float c - if month > 2 then 4716 else 4715 in
  let day = int_of_float (b -. d -. floor (30.6001 *. e)) in
  let t = clock_of_minutes (civil_minute -. (shift *. 1440.)) minutes whole in
  { year; month; day; hour = t.hour; minute = t.minute; second = t.second }

let normalize_angle degrees =
  (* The rounded sum is in [0,720], so one subtraction can replace a second
     floating remainder. TimeArithmetic.normalize_shifted includes 720,
     which can occur for values just below 360. *)
  let shifted = mod_float degrees 360. +. 360. in
  if shifted >= 720. then 0. else if shifted >= 360. then shifted -. 360. else shifted

let degrees_to_hours degrees = degrees /. 15.
let hours_to_degrees hours = hours *. 15.
let local_sidereal_time gmst longitude = normalize_angle (gmst +. longitude)

let greenwich_mean_sidereal_time ut =
  (* IAU 1982 GMST - UT1, expressed in turns per Julian century.
     TimeArithmetic.sidereal_turns and wrap_whole_turns justify this evaluation.
     JD's noon origin contributes half a turn. Dropping whole solar days
     before combining the terms preserves the sub-day rotation. *)
  let t = to_julian_centuries ut in
  let drift =
    (24110.54841 /. 86400.) +. 0.5
    +. t
       *. ((8640184.812866 /. 86400.)
          +. (t *. ((0.093104 /. 86400.) -. (t *. (0.0000062 /. 86400.)))))
  in
  let turns = ut -. floor ut +. drift in
  (turns -. floor turns) *. 360.

let greenwich_mean_sidereal_time_at_0h ut =
  let noon = Float.trunc ut in
  greenwich_mean_sidereal_time (noon +. civil_day_shift (ut -. noon) -. 0.5)

let gmst_rate_per_hour () = 360. /. 23.934469
let is_leap_year = Calendar_validation.is_leap_year
let days_in_month = Calendar_validation.days_in_month
let is_valid_date = Calendar_validation.is_valid_date
let is_valid_time = Calendar_validation.is_valid_time
let month_name = Calendar_validation.month_name

type validation = Calendar_diagnostics.validation = { valid : bool; errors : string array }

let validate_calendar_date_time = Calendar_diagnostics.validate
let format_julian_date jd = "JD " ^ Calendar_diagnostics.fixed_six jd

let format_sidereal_time degrees =
  Calendar_diagnostics.fixed_six degrees ^ "° ("
  ^ Calendar_diagnostics.fixed_six (degrees_to_hours degrees) ^ "h)"

type instant = { ut : ut; tt : tt; delta_t_seconds : float [@mel.as "deltaTSeconds"] }

let instant ?delta_t_seconds ut =
  if not (Float.is_finite ut) then invalid_arg "expected finite UT";
  let seconds = match delta_t_seconds with None -> delta_t_at ut | Some s -> s in
  if not (Float.is_finite seconds) then invalid_arg "expected finite delta T";
  let tt = ut +. (seconds /. Constants.seconds_per_day) in
  if not (Float.is_finite tt) then invalid_arg "expected finite TT";
  { ut; tt; delta_t_seconds = seconds }

(* Differentiate the offset in seconds, avoiding cancellation between Julian
   dates. At a delta-T knot this gives the centered, one-second convention. *)
(* TimeArithmetic.centered_rate gives this expression in TT days per UT day. *)
let tt_days_per_ut_day ut =
  let h = 1. /. 86400. in
  1. +. (0.5 *. (delta_t_at (ut +. h) -. delta_t_at (ut -. h)))

type local_day = {
  start_jd : ut; [@mel.as "startJD"]
  end_jd : ut; [@mel.as "endJD"]
  hours : float;
  start_offset : float; [@mel.as "startOffset"]
  end_offset : float; [@mel.as "endOffset"]
}

let gregorian_midnight ~year ~month ~day =
  if year < -271820 || year > 275759 || not (is_valid_date year month day) then
    invalid_arg "Invalid date";
  (* TimeArithmetic.unix_days: proleptic Gregorian days since 1970. *)
  let days =
    let y = float year -. if month <= 2 then 1. else 0. in
    let m = if month <= 2 then month + 9 else month - 3 in
    (365. *. y)
    +. floor (y /. 4.)
    -. floor (y /. 100.)
    +. floor (y /. 400.)
    +. float ((((153 * m) + 2) / 5) + day - 1)
    -. 719468.
  in
  ut_of_jd (Constants.unix_epoch_jd +. days)

let local_day_to_ut ~offset_at ~year ~month ~day =
  let days = jd_of_ut (gregorian_midnight ~year ~month ~day) -. Constants.unix_epoch_jd in
  let offset t =
    let x = (offset_at t [@u]) in
    if not (abs_float x <= 86400. && Float.is_integer x) then invalid_arg "Invalid UTC offset";
    x +. 0.
  in
  let midnight = days *. 86400. in
  let boundary target =
    (* IANA offsets are within one day, with at most one transition in this
       two-day window. Start with the earlier offset to resolve folds. *)
    let left = target -. 86400. in
    let before = offset left in
    let candidate = target -. before in
    let after = offset candidate in
    if after = before then (candidate, before)
    else
      let other = target -. after in
      if offset other = after then (other, after)
      else
        (* TimeArithmetic.resolve_boundary and firstChange_eq: the two offset
           trials straddle the gap. All Unix seconds and midpoint sums in
           the accepted civil year range are exactly representable. *)
        let rec transition lo hi =
          if hi -. lo <= 1. then hi
          else
            let mid = floor ((lo +. hi) *. 0.5) in
            if offset mid = before then transition mid hi else transition lo mid
        in
        (transition other candidate, after)
  in
  let a, oa = boundary midnight in
  if a +. oa >= midnight +. 86400. then invalid_arg "Skipped local date";
  let b, ob = boundary (midnight +. 86400.) in
  let jd t = ut_of_jd (Constants.unix_epoch_jd +. (t /. 86400.)) in
  {
    start_jd = jd a;
    end_jd = jd b;
    hours = (b -. a) /. 3600.;
    start_offset = oa /. 60.;
    end_offset = ob /. 60.;
  }
