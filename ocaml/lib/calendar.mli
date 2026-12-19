(** Calendar dates and Julian Dates ([Spec.Time.Calendar], [Spec.Time.jd]).

    Julian Dates are days as binary64 floats. Dates before 1582-10-15 are Julian calendar dates,
    from then on Gregorian (by the civil label, as historical records give them). The time scale
    is whatever the caller's clock is: a UT label gives a UT Julian Date. *)

(** [julian_date year month day hour minute second zone] is the Julian Date of a civil date and
    time in a zone [zone] hours east of UT. [year] and [month] are integers (as floats), [day] may
    be fractional, and [hour], [minute], [second] are any reals: hours of 24 and more, or negative
    values, roll over exactly ([Spec.Time.jd_hour_rollover]). *)
val julian_date : float -> float -> float -> float -> float -> float -> float -> float

(** A civil date and time; [second] keeps the fraction. *)
type civil = { year : int; month : int; day : int; hour : int; minute : int; second : float }

(** [from_julian_date jd] is the civil date and time (zone UT) of [jd], the inverse of
    [julian_date] ([Spec.Time.Calendar.round_trip]). *)
val from_julian_date : float -> civil

(** Julian centuries of 36525 days from J2000.0 (JD 2451545.0) ([Spec.Time.centuries]). *)
val julian_centuries : float -> float

(** The Julian Date [julian_centuries] centuries from J2000.0. *)
val from_julian_centuries : float -> float

(**/**)

val month_start : float -> float
val inv_146097 : float
val inv_7305 : float
val inv_306001 : float
