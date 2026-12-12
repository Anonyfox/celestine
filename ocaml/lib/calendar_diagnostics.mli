type validation = { valid : bool; errors : string array }

val validate : ?timezone:float -> Calendar_validation.calendar -> validation
(** Render all failures in reporting order, using ECMAScript number text. *)

val fixed_six : float -> string
