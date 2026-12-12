module T = Celestine.Time

let toJulianCenturies = T.to_julian_centuries
let fromJulianCenturies = T.from_julian_centuries
let deltaT = T.delta_t
let deltaTAt = T.delta_t_at
let toTT = T.to_tt
let toUT = T.to_ut
let utToTT = T.ut_to_tt
let ttToUT = T.tt_to_ut
let degreesToHours = T.degrees_to_hours
let hoursToDegrees = T.hours_to_degrees
let normalizeAngle = T.normalize_angle
let localSiderealTime = T.local_sidereal_time
let gmstRatePerHour = T.gmst_rate_per_hour
let fractionOfDayToTime = T.fraction_of_day_to_time
let timeToFractionOfDay = T.time_to_fraction_of_day
let fromJulianDate = T.from_julian_date
let isLeapYear = T.is_leap_year
let isValidTime = T.is_valid_time
let greenwichMeanSiderealTimeAt0h = T.greenwich_mean_sidereal_time_at_0h
let asUT = T.ut_of_jd
let asTT = T.tt_of_jd

