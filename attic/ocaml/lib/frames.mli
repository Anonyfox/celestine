type vector = { x : float; y : float; z : float }

type observer = { latitude : float; longitude : float; elevation : float }
(** Geodetic degrees east/north, elevation in metres. *)

type horizontal = {
  vector : vector;
  distance : float;
  altitude : float;
  azimuth : float;
  hour_angle : float; [@mel.as "hourAngle"]
}
(** Vector and distance in AU, geometric altitude and north-through-east azimuth and
    west-positive hour angle in degrees. *)

type site

val spherical_vector : float -> float -> float -> vector
(** Longitude and latitude in radians; the radius sets the output unit. *)

val sub : vector -> vector -> vector
val cross : vector -> vector -> vector
val dot : vector -> vector -> float
val norm : vector -> float
val mean_obliquity : Time.tt -> float
val true_obliquity : Time.tt -> float
val nutation_longitude : Time.tt -> float

val equatorial : float -> Position.t -> vector
(** Rotate an ecliptic position using the matching obliquity in degrees. *)

val prepare_site : observer -> Time.ut -> Time.tt -> site
val site : Time.tt -> observer -> site

val horizontal : site -> Position.t -> horizontal
(** The input is apparent geocentric, true equinox of date. Account for parallax
    and diurnal aberration. The result retains the geometric topocentric range. *)

val altitude_residual : (float -> float) -> site -> Position.t -> float
(** Centre altitude minus a threshold in degrees, as a function of distance in AU. *)

val hour_angle : site -> Position.t -> float
val au_km : float
val earth_radius_km : float
val site_at : Time.ut -> Time.tt -> observer -> site

val separation : vector -> vector -> float
(** Angle between nonzero vectors in radians. *)
val angular_radius : float -> float -> float
(** Spherical semidiameter in radians from radius in km and distance in AU. *)

val direction : site -> Position.t -> vector * float
(** Unnormalized apparent direction in a site-relative basis and geometric range in AU. *)
