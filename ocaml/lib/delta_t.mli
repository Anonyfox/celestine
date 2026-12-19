(** ΔT = TT − UT1 and the conversions between Terrestrial Time and UT1 ([Spec.Time]).

    ΔT follows the measured record (Stephenson, Morrison & Hohenkerk 2016 from 1000 CE, USNO from
    1660.5), linear between its knots, and outside it the physics of the Earth's tidal spin-down
    with the decade-scale residual relaxing to it (see the project's [ocaml/docs/time.md]). UT
    means UT1. *)

(** [delta_t jd_ut] is ΔT = TT − UT1 in seconds at the UT1 Julian Date [jd_ut]. *)
val delta_t : float -> float

(** [to_tt jd_ut] is the TT Julian Date of the UT1 Julian Date [jd_ut]. *)
val to_tt : float -> float

(** [to_ut jd_tt] is the UT1 Julian Date of the TT Julian Date [jd_tt] (two fixed-point steps,
    [Spec.Time.inverse_two_steps]). *)
val to_ut : float -> float

(**/**)

val spin_acceleration : float
val delta_t_accel : float
val extrap : float -> float -> float -> float -> float -> float
val delta_t_with : float array -> float array -> float -> float
