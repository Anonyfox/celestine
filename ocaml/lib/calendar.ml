(* Calendar ↔ Julian Date. Spec: formal/Spec/TimeCalendar.lean (Spec.Time.Calendar) and
   formal/Spec/Time.lean (Spec.Time.jd, Spec.Time.centuries). Julian Dates are binary64 days. *)

(* Floor of an exact quotient. For integer-valued |a| < 2^53 and integer b > 0 the rounded
   quotient's floor is exact (Spec.Time.Calendar.rounded_quotient_floor: the rounding error of
   a/b is below 1/b). *)
let[@inline] fdiv a b = Float.floor (a /. b)

(** Days before March 1 of March-based year [y], apart from the epoch constant:
    [Spec.Time.Calendar.years]. *)
let[@inline] years gregorian y =
  (* /4 as *0.25: division by a power of two is exact, so both are the same binary64 *)
  let base = (365.0 *. y) +. Float.floor (y *. 0.25) in
  if gregorian then base +. fdiv y 400.0 -. fdiv y 100.0 else base

(** [Spec.Time.Calendar.monthStart] for March-based month [m] (March = 0). *)
let[@inline] month_start m =
  (* fl(0.2) > 0.2, so exact multiples of 5 never round below their quotient; the 12 values
     m = 0..11 are checked exhaustively in ocaml/test/time_test.ml *)
  Float.floor (((153.0 *. m) +. 2.0) *. 0.2)

(** Gregorian from 1582-10-15 by the civil label (Spec.Time.Calendar.reform). *)
let[@inline] is_gregorian year month day =
  year > 1582.0 || (year = 1582.0 && (month > 10.0 || (month = 10.0 && day >= 15.0)))

(** [Spec.Time.jd]: Julian Date of a civil label; integer year and month, day may be fractional,
    hour/minute/second any real (hours ≥ 24 and negative values are exact: [jd_hour_rollover]),
    [zone] hours east of UT. *)
let julian_date year month day hour minute second zone =
  (* day ≥ 15 ⇔ ⌊day⌋ ≥ 15, so the label test needs no floor *)
  let g = is_gregorian year month day in
  let early = month <= 2.0 in
  let y = if early then year -. 1.0 else year in
  let m = if early then month +. 9.0 else month -. 3.0 in
  (* Spec.Time.Calendar.noon *)
  let noon = years g y +. month_start m +. day +. if g then 1721119.0 else 1721117.0 in
  noon +. ((hour -. zone -. 12.0 +. (minute /. 60.0) +. (second /. 3600.0)) /. 24.0)

type civil = { year : int; month : int; day : int; hour : int; minute : int; second : float }

(* Reciprocals rounded up, R = succ(fl(1/d)) ≥ 1/d: floor(n·R) = floor(n/d) for 0 ≤ n < 2^51
   (Spec.Numerics.floor_div_of_near). Literals, checked against Float.succ in time_test.ml. *)
let inv_146097 = 0.0000068447675174712695
let inv_7305 = 0.00013689253935660509
let inv_306001 = 0.0000032679631765909267

(** Inverse of [julian_date] (zone 0): [Spec.Time.Calendar.decode] and [round_trip] on the noon
    day number, then the time of day from the exact fraction since midnight. *)
let from_julian_date jd =
  let x = jd +. 0.5 in
  let z = Float.floor x in
  let f = x -. z in
  let g = z >= 2299161.0 in
  let b =
    if g then
      let a = Float.floor (((4.0 *. z) -. 7468865.0) *. inv_146097) in
      z +. 1.0 +. (a -. Float.floor (a *. 0.25)) +. 1524.0
    else z +. 1524.0
  in
  let c = Float.floor (((20.0 *. b) -. 2442.0) *. inv_7305) in
  let rem = b -. Float.floor (1461.0 *. c *. 0.25) in
  let e = Float.floor (10000.0 *. rem *. inv_306001) in
  (* 30.6001·e has the floor of 306001·e/10000 for e = 4..15 (Spec.Time.Calendar.month_floor;
     the 12 cases are checked exhaustively in time_test.ml) *)
  let day = rem -. Float.floor (30.6001 *. e) in
  let m = e -. 4.0 in
  let late = m >= 10.0 in
  let month = if late then m -. 9.0 else m +. 3.0 in
  let year = if late then c -. 4715.0 else c -. 4716.0 in
  let hour = Float.floor (f *. 24.0) in
  let s = (f *. 86400.0) -. (3600.0 *. hour) in
  let minute = Float.floor (s /. 60.0) in
  {
    year = Float.to_int year;
    month = Float.to_int month;
    day = Float.to_int day;
    hour = Float.to_int hour;
    minute = Float.to_int minute;
    second = s -. (60.0 *. minute);
  }

(** [Spec.Time.centuries]. *)
let[@inline] julian_centuries jd = (jd -. 2451545.0) /. 36525.0

let[@inline] from_julian_centuries t = 2451545.0 +. (t *. 36525.0)

