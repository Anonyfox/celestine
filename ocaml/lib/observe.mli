(** Observation: topocentric places, phase, angular separation, apparent disks and horizon
    altitudes.

    Spec: [formal/Spec/Observe.lean] ([Spec.Observe]). Inputs: the apparent geocentric positions of
    {!Ephemeris} (true equinox of date), sidereal time and obliquity of [Spec.Frames], ΔT of
    [Spec.Time].

    - Time: every date is a Julian Date in TT; the Earth's rotation is evaluated at
      UT1 = TT − ΔT.
    - Frame: right ascension and declination in the true equator and equinox of date; altitudes
      geometric and airless (no refraction).
    - Units: degrees, AU, metres for the observer's height.
    - Domain: that of {!Ephemeris.domain}; outside it the results are NaN. *)

(** {1 Observer} *)

type observer = { latitude : float; longitude : float; elevation : float }
(** Geodetic latitude and east longitude in degrees, height above the WGS84 ellipsoid in metres. *)

(** {1 Topocentric place} *)

type place = {
  right_ascension : float; [@mel.as "rightAscension"]
  declination : float;
  azimuth : float;
  altitude : float;
  hour_angle : float; [@mel.as "hourAngle"]
  distance : float;
}
(** Topocentric apparent right ascension and declination (degrees, true equator and equinox of
    date), airless geometric altitude, azimuth north through east, west-positive hour angle in
    [−180, 180] (degrees), and the geometric topocentric range (AU). *)

(** [observe b jd ob] is the topocentric apparent place of [b] for the observer [ob] at the TT
    Julian Date [jd]: parallax and diurnal aberration applied. *)
val observe : Ephemeris.body -> float -> observer -> place

(** {1 Phase and separation}

    Geocentric unless [observer] is given. *)

type phase = {
  elongation : float;
  phase_angle : float; [@mel.as "phaseAngle"]
  illumination : float;
  waxing : bool;
}
(** Elongation from the Sun and phase angle (degrees), illuminated fraction in [0, 1]
    ([Spec.Observe.illuminated_bounds]), and whether the elongation is increasing eastward
    (the body's longitude less than 180° ahead of the Sun's). *)

(** [phase b jd] is the phase of [b] at the TT Julian Date [jd]; the phase angle is the angle at
    the body between the Sun and the observer. *)
val phase : ?observer:observer -> Ephemeris.body -> float -> phase

(** [separation a b jd] is the apparent angular separation (degrees, [0, 180]) of [a] and [b] at
    the TT Julian Date [jd]. *)
val separation : ?observer:observer -> Ephemeris.body -> Ephemeris.body -> float -> float

(** {1 Disks and horizons} *)

(** [disk_radius b jd] is the apparent semidiameter (degrees) of [b] at the TT Julian Date [jd]
    from its mean or equatorial radius: NaN for bodies without a disk (anything but the Sun, the
    Moon, the planets and Pluto). *)
val disk_radius : ?observer:observer -> Ephemeris.body -> float -> float

(** A horizon event: [Standard] rise and set (upper limb, 34′ refraction), the [Civil],
    [Nautical] and [Astronomical] twilights (the centre at −6°, −12°, −18°), or a given
    geometric [Altitude] in degrees. *)
type horizon = Altitude of float | Standard | Civil | Nautical | Astronomical

(** [horizon_altitude b h au] is the geometric centre altitude (degrees) of [b] that marks the
    event [h] at the topocentric distance [au] (AU): for [Standard], −(34′ + the semidiameter of
    [b], 0 for bodies without a disk); otherwise the fixed altitude. *)
val horizon_altitude : Ephemeris.body -> horizon -> float -> float

(**/**)

(** A site at an instant: the local apparent sidereal angle, the observer's position (AU) and
    velocity (AU/day) in the true equator and equinox of date, the geodetic latitude, the true
    obliquity (radians), and the TT Julian Date for the bodies. *)
type site = {
  tt : float;
  theta : float;
  sphi : float;
  cphi : float;
  o : float array;
  eps : float;
  dpsi : float;  (** nutation in longitude, radians *)
}

val au_km : float
val site_with : tt:float -> theta:float -> observer -> site
val site : float -> observer -> site
val place : site -> Ephemeris.position -> place
val topocentric_state : site -> Ephemeris.body -> float array
val apparent : site -> Ephemeris.body -> Ephemeris.position
val phase_core : observer option -> Ephemeris.body -> float -> float array
val radius_km : Ephemeris.body -> float option
val observer_of : float -> float -> float -> observer
val opt : bool -> float -> float -> float -> observer option
val observe_at : int -> float -> float -> float -> float -> place
val phase_at : int -> float -> bool -> float -> float -> float -> phase
val separation_at : int -> int -> float -> bool -> float -> float -> float -> float
val disk_radius_at : int -> float -> bool -> float -> float -> float -> float
val horizon_altitude_at : int -> int -> float -> float -> float
