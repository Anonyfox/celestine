(** Geocentric apparent positions of the Sun, the Moon, the planets, Pluto, Chiron, the four large
    asteroids and the lunar points.

    Spec: [formal/Spec/Ephemeris.lean] ([Spec.Ephemeris]; the Moon and the lunar points
    [Spec.Moon], the orbital helpers [Spec.Orbit]). Heliocentric states come from the derived
    ephemeris in the mean ecliptic and equinox of J2000 and are rotated into the frame of date by
    the precession of [Spec.Frames]. Light time and first-order annual aberration are applied.

    - Time: every date is a Julian Date in TT (equal to TDB within 1.7 ms).
    - Frame: mean ecliptic and equinox of date; with [~nutation:true] the true equinox of date
      (nutation in longitude added).
    - Units: degrees, AU, degrees per day.
    - Domain: 1000–3000 CE for the Sun, the Moon, the planets, Pluto and the lunar points;
      1800–2200 CE for Chiron, Ceres, Pallas, Juno and Vesta (see {!domain}). Outside it every
      float field of a {!type-position} is NaN. *)

(** {1 Bodies} *)

(** The bodies and lunar points. [NorthNode], [SouthNode] and [Lilith] are the mean points;
    [TrueNorthNode], [TrueSouthNode] and [TrueLilith] the points of the Moon's osculating
    geocentric orbit. [Lilith] is the lunar apogee (Black Moon Lilith). *)
type body =
  | Sun | Moon | Mercury | Venus | Mars | Jupiter | Saturn | Uranus | Neptune | Pluto
  | NorthNode | SouthNode | TrueNorthNode | TrueSouthNode | Lilith | TrueLilith
  | Chiron | Ceres | Pallas | Juno | Vesta

(** Every body, in declaration order. *)
val bodies : body array

(** The constructor names of {!val-bodies}, index for index (["Sun"], ["Moon"], …). *)
val body_names : string array

(** {1 Positions} *)

(** A geocentric apparent position: ecliptic [longitude] in degrees [\[0, 360)], ecliptic
    [latitude] in degrees, [distance] from Earth in AU, [longitude_speed] in degrees per day, and
    [is_retrograde] (the longitude decreasing). Lunar points have latitude and distance 0.
    Without speed, [longitude_speed] is 0 and [is_retrograde] false. *)
type position = {
  longitude : float;
  latitude : float;
  distance : float;
  longitude_speed : float; [@mel.as "longitudeSpeed"]
  is_retrograde : bool; [@mel.as "isRetrograde"]
}

(** [position b jd] is the apparent position of [b] at the TT Julian Date [jd].
    [speed] (default [true]) computes the analytic [longitude_speed] and [is_retrograde];
    [nutation] (default [false]) refers the longitude to the true equinox of date. Every float
    field is NaN outside the body's {!domain}. *)
val position : ?speed:bool -> ?nutation:bool -> body -> float -> position

(** [positions bs jd] is [position b jd] for each body of [bs], in order, sharing the frame of
    date and Earth's state (cheaper than separate calls). *)
val positions : ?speed:bool -> ?nutation:bool -> body array -> float -> position array

(** [sun_position jd] equals [position Sun jd] and references only Earth's series. *)
val sun_position : ?speed:bool -> ?nutation:bool -> float -> position

(** [moon_position jd] equals [position Moon jd] and references only the Moon's series.
    Distance in AU. *)
val moon_position : ?speed:bool -> ?nutation:bool -> float -> position

(** [domain b] is the span [(lo, hi)] of [b], in days from {!j2000} (TT): ±365250 days
    (1000–3000 CE) for the Sun, the Moon, the planets, Pluto and the lunar points, ±73050 days
    (1800–2200 CE) for Chiron, Ceres, Pallas, Juno and Vesta. Bounds inclusive. *)
val domain : body -> float * float

(** {1 Lunar points}

    Longitudes in the mean ecliptic and equinox of date (degrees [\[0, 360)]), rates in degrees
    per day, retrograde when the rate is negative. These functions do not check the domain:
    outside 1000–3000 CE they extrapolate instead of returning NaN ({!val-position} does return NaN
    there for the lunar points). *)

(** The lunar nodes. *)
module Node : sig
  type t = {
    north_node : float; [@mel.as "northNode"]  (** ascending node longitude *)
    south_node : float; [@mel.as "southNode"]  (** descending node, 180° beyond *)
    speed : float;  (** rate of both, degrees per day *)
    is_retrograde : bool; [@mel.as "isRetrograde"]  (** the rate is negative *)
  }
end

(** The lunar apogee (Lilith). *)
module Apogee : sig
  type t = {
    longitude : float;
    speed : float;  (** degrees per day *)
    is_retrograde : bool; [@mel.as "isRetrograde"]  (** the rate is negative *)
  }
end

(** Mean node at a TT Julian Date: the Delaunay polynomial Ω of [Spec.Frames]. *)
val mean_node_of : float -> Node.t

(** True node at a TT Julian Date: the ascending node of the Moon's osculating geocentric orbit
    ([Spec.Moon.node_on_ecliptic]), with its analytic rate. *)
val true_node_of : float -> Node.t

(** Mean Lilith at a TT Julian Date: the mean apogee ϖ + 180°, ϖ = F + Ω − l from the Delaunay
    polynomials ([Spec.Moon.mean_perigee]). *)
val mean_lilith_of : float -> Apogee.t

(** True Lilith at a TT Julian Date: the apogee of the Moon's osculating geocentric orbit, with
    its analytic rate. *)
val true_lilith_of : float -> Apogee.t

(** {1 Nutation} *)

(** [nutation_at jd] is [[| Δψ; Δε; Δψ̇; Δε̇ |]] at a TT Julian Date: nutation in longitude and
    obliquity (degrees) and their rates (degrees per day), the series of [Spec.Frames]. *)
val nutation_at : float -> float array

(** [nutation_lon jd] is [(Δψ, Δψ̇)]: nutation in longitude (degrees) and its rate (degrees per
    day) at a TT Julian Date. *)
val nutation_lon : float -> float * float

(** {1 Time} *)

(** The J2000.0 epoch, Julian Date 2451545.0 (TT). *)
val j2000 : float

(** [centuries jd] is the number of Julian centuries (36525 days) from {!j2000} to the TT Julian
    Date [jd], the argument [t] of the orbital helpers below. *)
val centuries : float -> float

(** {1 Orbital helpers}

    For the physical bodies; [Sun] stands for Earth's heliocentric orbit. They raise
    [Invalid_argument] for a lunar point. No domain check. *)

(** [mean_elements b t] is the mean base orbit of [b] at [t] (Julian centuries TT, {!centuries})
    in the mean ecliptic and equinox of J2000 ([Spec.Orbit]):
    [[| a (AU); e; i; Ω; ϖ; λ; n |]], angles in degrees ([Ω], [ϖ], [λ] in [\[0, 360)]), the mean
    daily motion [n] in degrees per day. *)
val mean_elements : body -> float -> float array

(** [heliocentric ~date b t] is the heliocentric geometric position of [b] at [t] (Julian
    centuries TT) as [[| longitude; latitude; distance |]] (degrees, degrees, AU), in the mean
    ecliptic and equinox of date if [date], else of J2000. *)
val heliocentric : date:bool -> body -> float -> float array

(** [kepler_anomalies m e] solves Kepler's equation E − e sin E = M for the mean anomaly [m]
    (degrees) and eccentricity [e] (elliptic, [0 <= e < 1]) by the solver of [Spec.Orbit]:
    [[| E; ν; r/a |]], the eccentric and true anomalies in degrees and the radius over the
    semi-major axis. *)
val kepler_anomalies : float -> float -> float array

(** [lunar_arguments t] are the Moon's mean arguments at [t] (Julian centuries TT) in degrees
    [\[0, 360)], mean ecliptic and equinox of date:
    [[| L = F + Ω; D; l′; l; F; Ω; ϖ = F + Ω − l |]]. *)
val lunar_arguments : float -> float array

(**/**)

val c_au_day : float
val gm_sun : float
val rad_to_deg : float
val date_frame : float -> float array * float array
val earth_state : float -> float array -> unit
val no_nutation : float array
val apparent :
  float array * float array -> Ephemeris_types.body -> float -> float array -> speed:bool -> float array -> position
val moon_apparent : float array * float array -> float -> speed:bool -> float array -> position
val data : body -> Ephemeris_types.body
val is_point : body -> bool
val with_sun : body -> float -> float array
val state_of_date : body -> float -> float array
val position_at : int -> float -> bool -> bool -> position
val positions_at : int array -> float -> bool -> bool -> position array
val sun_position_at : float -> bool -> bool -> position
val moon_position_at : float -> bool -> bool -> position
val mercury_position_at : float -> bool -> bool -> position
val venus_position_at : float -> bool -> bool -> position
val mars_position_at : float -> bool -> bool -> position
val jupiter_position_at : float -> bool -> bool -> position
val saturn_position_at : float -> bool -> bool -> position
val uranus_position_at : float -> bool -> bool -> position
val neptune_position_at : float -> bool -> bool -> position
val pluto_position_at : float -> bool -> bool -> position
val chiron_position_at : float -> bool -> bool -> position
val ceres_position_at : float -> bool -> bool -> position
val pallas_position_at : float -> bool -> bool -> position
val juno_position_at : float -> bool -> bool -> position
val vesta_position_at : float -> bool -> bool -> position
val mean_elements_at : int -> float -> float array
val heliocentric_at : int -> bool -> float -> float array
val lunar_arguments_at : float -> float array
val domain_at : int -> float array
