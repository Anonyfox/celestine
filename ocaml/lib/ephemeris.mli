type position = Position.t = {
  longitude : float;
  latitude : float;
  distance : float;
  longitude_speed : float; [@mel.as "longitudeSpeed"]
  is_retrograde : bool; [@mel.as "isRetrograde"]
}
(** Apparent geocentric longitude and latitude in degrees, distance in AU, longitude speed in
    degrees/day. Default frame: mean ecliptic/equinox of date. *)

type epoch
(** Immutable Earth observation state, shareable across bodies. *)

val at_tt : ?include_speed:bool -> ?include_nutation:bool -> Time.tt -> epoch
(** Speed defaults to true. Disabling it returns zero speed and a false retrograde flag.
    Nutation defaults to false. Enable it for the true equinox of date. *)

val sun_at : epoch -> position
val mercury_at : epoch -> position
val get_sun_position : ?include_speed:bool -> ?include_nutation:bool -> Time.tt -> position
val get_mercury_position : ?include_speed:bool -> ?include_nutation:bool -> Time.tt -> position

type body =
  [ `Sun
  | `Moon
  | `Mercury
  | `Venus
  | `Mars
  | `Jupiter
  | `Saturn
  | `Uranus
  | `Neptune
  | `Pluto
  | `Chiron
  | `Ceres
  | `Pallas
  | `Juno
  | `Vesta
  | `NorthNode
  | `SouthNode
  | `TrueNorthNode
  | `TrueSouthNode
  | `Lilith
  | `TrueLilith ]

val get_position : ?include_speed:bool -> ?include_nutation:bool -> body -> Time.tt -> position
(** Chiron, Ceres, Pallas, Juno and Vesta use the fitted series from JD 2378497 through 2524594
    TT inclusive and the Keplerian approximation outside. The same selection applies to
    [positions_at] and [get_all_positions]. *)

val get_all_positions :
  ?include_speed:bool -> ?include_nutation:bool -> body array -> Time.tt -> position array
(** Results follow input order. All heliocentric bodies share the Earth calculation. *)

val positions_at : ?include_speed:bool -> ?include_nutation:bool -> Time.tt -> body -> position
val position_at : epoch -> body -> position

module Frames = Frames

val observe : body -> Time.tt -> Frames.observer -> Frames.horizontal

type horizon = [ `Altitude of float | `Sunrise | `Moonrise | `Civil | `Nautical | `Astronomical ]

val horizon_altitude : body -> horizon -> float -> float
(** Geometric centre altitude in degrees for the given topocentric distance (AU).
    Sunrise and moonrise use the upper limb and 34 arcminutes of refraction.
    Twilight uses the Sun's centre. Numeric thresholds accept physical bodies. *)

val altitude_residual_at : body -> Frames.observer -> horizon -> Time.tt -> float
(** Prepare an observer once and evaluate the signed altitude residual in degrees over time. *)

val hour_angle_at : body -> Frames.observer -> Time.tt -> float
(** West-positive topocentric hour angle in degrees, in the interval [-180,180]. *)

type phase = {
  elongation : float;
  phase_angle : float; [@mel.as "phaseAngle"]
  illumination : float;
  waxing : bool;
}

val phase_of_positions : position -> position -> phase
(** Moon followed by Sun, in the same frame and at the same epoch. *)

val moon_phase : Time.tt -> phase
val model_boundaries : body -> (Time.tt * Time.tt) option

module Lunar_orbit = Lunar_orbit

val body_name : body -> string
val observer_at : Time.instant -> Frames.observer -> body -> Frames.horizontal

type pair_geometry = { separation : float; first_distance : float; second_distance : float }
val pair_geometry : ?observer:Frames.observer -> body -> body -> Time.tt -> pair_geometry
(** Apparent centre separation in degrees and the two geometric ranges in AU.
    Partial application prepares the observer for repeated epochs. *)
val angular_separation : ?observer:Frames.observer -> body -> body -> Time.tt -> float
val disk_radius : body -> float -> float
(** Apparent spherical semidiameter in degrees at a given range in AU. *)
