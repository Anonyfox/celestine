module Constants = Time_constants

(** Julian centuries relative to the J2000 epoch. Neither conversion changes the time scale of
    its argument. *)

val to_julian_centuries : float -> float
val from_julian_centuries : float -> float

type ut = private float
(** Distinct Julian dates with the same unboxed representation. The constructors label an
    external JD; only [to_tt] and [to_ut] change scale. *)

type tt = private float

external ut_of_jd : float -> ut = "%identity"
external tt_of_jd : float -> tt = "%identity"
external jd_of_ut : ut -> float = "%identity"
external jd_of_tt : tt -> float = "%identity"
val delta_t_at : ut -> float
val delta_t : int -> int -> float
val to_tt : ut -> tt
val to_ut : tt -> ut

val ut_to_tt : ut -> int -> int -> tt
(** Legacy conversions using the model at the middle of the supplied month. *)

val tt_to_ut : tt -> int -> int -> ut

type calendar = {
  year : int;
  month : int;
  day : int;
  hour : float;
  minute : float;
  second : float;
}

type clock = { hour : float; minute : float; second : float }

val to_julian_date : ?timezone:float -> calendar -> ut

val julian_date :
  ?hour:float ->
  ?minute:float ->
  ?second:float ->
  year:int ->
  month:int ->
  day:int ->
  unit ->
  ut

val from_julian_date : ut -> calendar
val time_to_fraction_of_day : float -> float -> float -> float
val fraction_of_day_to_time : float -> clock
val degrees_to_hours : float -> float
val hours_to_degrees : float -> float
val normalize_angle : float -> float
val greenwich_mean_sidereal_time : ut -> float
val greenwich_mean_sidereal_time_at_0h : ut -> float
val gmst_rate_per_hour : unit -> float
val local_sidereal_time : float -> float -> float
val is_leap_year : int -> bool
val days_in_month : int -> int -> int
val month_name : int -> string
val is_valid_date : int -> int -> int -> bool
val is_valid_time : float -> float -> float -> bool

type validation = { valid : bool; errors : string array }

val validate_calendar_date_time : ?timezone:float -> calendar -> validation
val format_julian_date : float -> string
val format_sidereal_time : float -> string

type instant = private { ut : ut; tt : tt; delta_t_seconds : float [@mel.as "deltaTSeconds"] }

val instant : ?delta_t_seconds:float -> ut -> instant
(** Resolve once from UT. An explicit offset is TT minus UT, in seconds. *)

val tt_days_per_ut_day : ut -> float

val gregorian_midnight : year:int -> month:int -> day:int -> ut
(** Proleptic Gregorian midnight at Greenwich. *)

type local_day = {
  start_jd : ut; [@mel.as "startJD"]
  end_jd : ut; [@mel.as "endJD"]
  hours : float;
  start_offset : float; [@mel.as "startOffset"]
  end_offset : float; [@mel.as "endOffset"]
}

val local_day_to_ut :
  offset_at:((float -> float)[@u]) -> year:int -> month:int -> day:int -> local_day
(** Proleptic Gregorian date. The supplied IANA zone rule returns seconds east of UTC at a Unix
    second. The search assumes integral offsets within one day and at most one transition
    within one day on either side of each local midnight. Skipped dates raise Invalid_argument. *)
