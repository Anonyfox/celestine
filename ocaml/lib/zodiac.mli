(** The tropical zodiac: a longitude split into sign, degrees, minutes and seconds; sign
    properties (element, modality, polarity); essential dignities of the ten planets. Spec:
    [Spec.Zodiac] (formal/Spec/Zodiac.lean).

    Longitudes are ecliptic, in degrees. Signs are indices 0 (Aries) … 11 (Pisces), each 30°
    wide starting at [30° × index]. Planets are indices 0 … 9 into {!planet_names} (Sun, Moon,
    Mercury, Venus, Mars, Jupiter, Saturn, Uranus, Neptune, Pluto). Functions taking a sign or
    planet index do not check its range. *)

(** {1 Signs} *)

val sign_names : string array
(** Sign names by sign index: ["Aries"] … ["Pisces"]. *)

val sign_symbols : string array
(** Unicode sign glyphs by sign index, U+2648 … U+2653. *)

val element_names : string array
(** [[| "Fire"; "Earth"; "Air"; "Water" |]]. *)

val modality_names : string array
(** [[| "Cardinal"; "Fixed"; "Mutable" |]]. *)

val polarity_names : string array
(** [[| "Positive"; "Negative" |]]. *)

val element : int -> string
(** [element sign] is the sign's element name: index [sign mod 4] of {!element_names}. *)

val modality : int -> string
(** [modality sign] is the sign's modality name: index [sign mod 3] of {!modality_names}. *)

val polarity : int -> string
(** [polarity sign] is the sign's polarity name: index [sign mod 2] of {!polarity_names}. *)

(** {1 Positions} *)

type position = {
  sign : int;  (** sign index, 0 … 11 *)
  signName : string;  (** [sign_names.(sign)] *)
  longitude : float;  (** the longitude reduced to [\[0, 360)] *)
  degreeInSign : float;  (** degrees past the start of the sign, [\[0, 30)] *)
  degree : int;  (** whole degrees of [degreeInSign], 0 … 29 *)
  minute : int;  (** whole arcminutes, 0 … 59 *)
  second : int;  (** arcseconds rounded half up, clamped to 0 … 59 *)
  formatted : string;  (** e.g. ["15°30'00\" Aries"] *)
}
(** A longitude placed in the zodiac. *)

val ecliptic_to_zodiac : float -> position
(** [ecliptic_to_zodiac lon] places the ecliptic longitude [lon] (degrees, any finite value) in
    its sign. Degrees and minutes are truncated, seconds rounded half up and clamped to 59, so
    the fields never carry into the next unit. The input must be finite. *)

type format_options = {
  includeSeconds : bool option;  (** default [true] *)
  includeSign : bool option;  (** default [true] *)
  useSymbol : bool option;  (** sign glyph instead of name; default [false] *)
  decimalDegrees : bool option;
      (** [degreeInSign] with two decimals instead of DMS; default [false] *)
}
(** Options of {!format_position}; [None] fields take the default. *)

val format_position : position -> format_options option -> string
(** [format_position p options] formats [p] as degrees, minutes and seconds (["15°30'45\""]),
    degrees and minutes (["15°30'"]) or decimal degrees (["15.51°"]), followed by a space and
    the sign name or glyph unless [includeSign] is [false]. *)

(** {1 Essential dignities} *)

val planet_names : string array
(** Planet names by planet index: ["Sun"] … ["Pluto"]. *)

val planet_symbols : string array
(** Unicode planet glyphs by planet index. *)

val planet_index : string -> int
(** [planet_index name] is the index of [name] in {!planet_names}, or [-1]. *)

val rulerships : int array array
(** Signs ruled by each planet (domicile), by planet index: one or two sign indices. *)

val exaltation_sign : int array
(** Sign of exaltation by planet index, [-1] for none (Uranus, Neptune, Pluto). *)

val exaltation_degree : int array
(** Degree of exaltation within {!exaltation_sign} by planet index, [-1] for none. *)

val sign_ruler : int array
(** Primary ruler of each sign (the modern ruler where one exists), as a planet index, by sign
    index. *)

val sign_traditional_ruler : int array
(** Traditional ruler of each sign, as a planet index, by sign index. *)

val state_names : string array
(** Dignity states: [[| "Domicile"; "Exaltation"; "Peregrine"; "Detriment"; "Fall" |]]. *)

val state_strength : int array
(** Score of each state in {!state_names}: 5, 4, 0, -5, -4. *)

type dignity = {
  planet : string;  (** the name passed in *)
  sign : int;  (** sign index *)
  state : string;  (** an entry of {!state_names} *)
  strength : int;  (** the matching entry of {!state_strength} *)
  description : string;  (** e.g. ["Mars in detriment (opposite Aries)"] *)
}
(** The essential dignity of a planet in a sign. *)

val planetary_dignity : string -> int -> int -> float option -> dignity
(** [planetary_dignity name planet sign degree] is the dignity of planet index [planet] (0 … 9)
    in sign index [sign]: domicile if it rules the sign, else detriment if it rules the opposite
    sign, else exaltation or fall (the sign opposite exaltation), else peregrine. [name] is used
    in the result's [planet] and [description]; [degree] (degrees within the sign), when its
    whole part equals the exaltation degree, marks an exaltation as exact in the description. *)

val is_ruler : int -> int -> bool
(** [is_ruler planet sign]: [planet] rules [sign] (domicile). *)

val is_detriment : int -> int -> bool
(** [is_detriment planet sign]: [planet] rules the sign opposite [sign]. *)

val is_exalted : int -> int -> bool
(** [is_exalted planet sign]: [sign] is the planet's sign of exaltation. *)

val is_fall : int -> int -> bool
(** [is_fall planet sign]: [sign] is opposite the planet's sign of exaltation. *)

(**/**)

val inv30 : float
