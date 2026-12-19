(** A chart for one moment and one place. Spec: [Spec.Chart] (formal/Spec/Chart.lean).

    Composes the other modules: the positions of the requested bodies at one instant
    ({!Ephemeris.val-positions}), local sidereal time and obliquity at the same instant, the angles
    and house cusps of {!Houses}, the house of every body, sect (day or night) and the lots of
    Fortune and Spirit. Times are Julian Dates: TT for the bodies and the frame, UT for the
    Earth's rotation. Angles in degrees; longitudes in [\[0, 360)]. *)

type body = Ephemeris.body

val system_names : string array
(** House systems by index: [0] placidus, [1] koch, [2] equal, [3] whole-sign, [4] porphyry, [5]
    regiomontanus, [6] campanus. *)

(** The numbers of a chart. *)
type core = {
  positions : Ephemeris.position array;  (** requested bodies, in order *)
  houses : int array;  (** house of each requested body *)
  lst : float;
  obliquity : float;
  ascendant : float;
  midheaven : float;
  system : int;  (** the system used *)
  cusps : float array;
  day : bool;
  lots : float array;  (** Fortune, Spirit *)
  lot_houses : int array;
}
(** [lst] is the local sidereal time (RAMC) and [obliquity] the obliquity of the ecliptic: mean
    values, or apparent sidereal time and true obliquity with nutation. [cusps] are the twelve
    cusps of houses 1 … 12. [system] is the index into {!system_names} actually used: Porphyry
    (4) when Placidus or Koch was requested inside a polar circle. [day] is true when the Sun's
    centre is above the horizon. [lots] are the Lots of Fortune and Spirit: by day ASC + Moon −
    Sun and ASC + Sun − Moon, by night the two exchanged. [lot_houses] are the houses of the two
    [lots]. Houses are numbered 1 … 12. *)

val compute : body array -> float -> float -> float -> float -> int -> nutation:bool -> core
(** [compute bodies jd_tt jd_ut latitude east_longitude system ~nutation] is the chart of
    [bodies] at TT Julian Date [jd_tt], with the Earth's rotation at UT Julian Date [jd_ut], for
    geographic [latitude] and [east_longitude] (degrees, east positive) and house system index
    [system] (see {!system_names}; an index outside 0 … 5 means campanus). With [nutation] the
    longitudes include nutation in longitude and the frame uses apparent sidereal time and true
    obliquity; without, mean sidereal time and mean obliquity (as {!Ephemeris.val-positions}). The
    Sun and the Moon are computed for sect and the lots even when not in [bodies]. *)

val house_of : float array -> float -> int
(** [house_of cusps lon] is the house 1 … 12 containing longitude [lon]: the [i] with [lon] on
    the half-open arc from cusp [i] forward to cusp [i + 1]. Returns 1 when the twelve cusps are
    degenerate. *)

(**/**)

val fwd : float -> float -> float
val compute_at : int array -> float -> float -> float -> float -> int -> bool -> core
