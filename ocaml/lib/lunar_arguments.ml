open Angular_geometry

let centuries = Time.to_julian_centuries

(* ELP/MPP02 lunar-laser-ranging adjustment (Chapront & Francou, 2003).
   The Delaunay arguments are W1 − Earth + 180°, Earth − perihelion,
   W1 − W2 and W1 − W3, respectively. Their common inertial origin cancels.
   W1 by itself is measured along the moving ecliptic from its J2000
   departure point. Add IAU 2006 general precession in longitude, p_A, to
   express mean longitude from the equinox of date. Units are arcseconds and
   Julian centuries from J2000. Both evaluators use the same coefficients. *)
(* Each tuple holds the constant through fifth-degree coefficients. *)
let value (a, b, c, d, e, f) t =
  a +. (t *. (b +. (t *. (c +. (t *. (d +. (t *. (e +. (t *. f)))))))))

let rate (_, b, c, d, e, f) t =
  b +. (t *. ((2. *. c) +. (t *. ((3. *. d) +. (t *. ((4. *. e) +. (t *. 5. *. f)))))))

let mean_longitude t = value Moon_series.longitude_law t /. 3600.
let mean_longitude_rate t = rate Moon_series.longitude_law t /. 3600.
let angle law t = radians /. 3600. *. value law t
let angular_rate law t = radians /. 3600. *. rate law t

(* Meeus mean node and apogee, in degrees. *)
let mean_node t =
  value (125.0445479, -1934.1362891, 0.0020754, 1. /. 467441., -1. /. 60616000., 0.) t

let mean_apogee t =
  value (263.3532465, 4069.0137287, -0.01032, -1. /. 80053., 1. /. 18999000., 0.) t
