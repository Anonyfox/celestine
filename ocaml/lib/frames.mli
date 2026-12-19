(** Obliquity, nutation and sidereal time ([Spec.Frames]).

    Derived from the model's own Earth rotation and orbit (precession ≈ IAU 2006, nutation of a
    non-rigid Earth); see the project's [ocaml/docs/frames.md] for the derivation and its
    measured agreement with IAU 2006/2000A. Angles in degrees. *)

(** Mean obliquity ε{_A} of the ecliptic at a TT Julian Date. *)
val mean_obliquity : float -> float

(** True obliquity ε{_A} + Δε at a TT Julian Date. *)
val true_obliquity : float -> float

(** Nutation in longitude (Δψ) and in obliquity (Δε), degrees. *)
type nutation = { longitude : float; obliquity : float }

(** Nutation at a TT Julian Date. *)
val nutation : float -> nutation

(** Earth Rotation Angle at a UT1 Julian Date, in [\[0, 360)] ([Spec.Frames.era]). Only the day
    fraction enters with factor one, so precision holds for any date. *)
val earth_rotation_angle : float -> float

(** Greenwich mean sidereal time at a UT1 Julian Date, in [\[0, 360)]. *)
val gmst : float -> float

(** Greenwich apparent sidereal time at a UT1 Julian Date (GMST plus the equation of the
    equinoxes Δψ cos ε{_A}), in [\[0, 360)]. *)
val gast : float -> float

(** [local_sidereal_time gst east_longitude] is a Greenwich sidereal time moved to a geographic
    longitude (degrees east), in [\[0, 360)]. *)
val local_sidereal_time : float -> float -> float

(**/**)

val mean_obliquity_t : float -> float
val apparent_frame : float -> float -> float * float
