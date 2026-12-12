type angles = {
  ascendant : float;
  midheaven : float;
  descendant : float;
  imum_coeli : float; [@mel.as "imumCoeli"]
}

type system =
  [ `equal | `whole_sign | `porphyry | `placidus | `koch | `regiomontanus | `campanus ]

type frame
(** Geometry shared across systems at one instant and latitude. *)

type division = private {
  requested : system;
  system : system;
  angles : angles;
  cusps : float array;
  decreasing : bool;
}

val frame : armc:float -> latitude:float -> obliquity:float -> frame
(** Explicit mean sidereal angle (ARMC), latitude and mean obliquity, all in degrees. *)

val at_ut : latitude:float -> longitude:float -> Time.ut -> frame

val angles : latitude:float -> longitude:float -> Time.ut -> angles
(** Geometric axes; division angles additionally follow the selected polar convention. *)

val divide : frame -> system -> division
(** The effective system can differ from the requested system at polar latitudes. *)

val house_of : division -> float -> int

(** 1-based house number; each cusp belongs to the house it starts. *)

val systems : unit -> system array
val all : frame -> division array

val at_scales : latitude:float -> longitude:float -> Time.ut -> Time.tt -> frame
(** UT determines rotation, TT determines mean obliquity. *)

val cusp_width : division -> int -> float
(** Oriented width in degrees of a 1-based house. *)

val shift_angles : angles -> float -> angles
val frame_angles : frame -> angles
val copy_division : division -> division
val rising_armc : latitude:float -> obliquity:float -> float -> float
(** Local sidereal angle in degrees at eastern horizon crossing; non-rising longitudes
    yield NaN. Latitude, obliquity and ecliptic longitude are in degrees. *)

val of_cusps : requested:system -> system:system -> angles:angles -> float array -> division
(** Restore an ordered twelve-cusp division from chart data. *)

type axis = [ `ascendant | `midheaven | `descendant | `imumCoeli ]
val axis_at : axis -> latitude:float -> longitude:float -> Time.ut -> float
val validate_site : latitude:float -> longitude:float -> Time.ut -> unit
val axis_level : axis -> latitude:float -> float -> float -> float * float * float
(** Coefficients of the oriented longitude residual a cos(ARMC) + b sin(ARMC) + k,
    for a target longitude and mean obliquity in degrees. Its sign locally follows
    increasing longitude at the requested ray and decreases at the opposite ray. *)
