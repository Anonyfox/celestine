(** Generated data: the derived precession, obliquity, sidereal-time and nutation series
    ([ocaml/gen/frames_gen.ml], [Spec.Frames]). Internal; use {!Frames}. *)

(**/**)

type series = { dpsi : float; deps : float }
val initial_axis : float array
val obliquity : float array
val fw_gamma : float array
val fw_phi : float array
val fw_psi : float array
val gmst : float array
val arg_l : float array
val arg_lp : float array
val arg_f : float array
val arg_d : float array
val arg_om : float array
val truncation_psi : float
val truncation_eps : float
val fit_residual_psi : float
val fit_residual_eps : float
val fit_residual_gmst : float
val obliquity_deg : float -> float
val gmst_minus_era_deg : float -> float
val arg_l_rad : float -> float
val arg_lp_rad : float -> float
val arg_f_rad : float -> float
val arg_d_rad : float -> float
val arg_om_rad : float -> float
val nutation_terms : int
val nutation_series :
  float ->
  float ->
  float ->
  float ->
  float -> float -> float -> float -> float -> float -> float -> series
val nutation_multipliers : int array
val nutation_coefficients : float array
