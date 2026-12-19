(** Aspects between ecliptic longitudes: angular separation, matching against fourteen aspect
    types with orbs, strength, applying or separating, out-of-sign aspects, and the patterns
    built from them (T-square, grand trine, grand cross, yod, kite, mystic rectangle, stellium).
    Spec: [Spec.Aspects] (formal/Spec/Aspects.lean).

    Angles are in degrees. Longitudes may be any real number and are reduced to [\[0, 360)];
    speeds are in degrees per day. Signs are the 30° signs of {!Zodiac}, indices 0 … 11. Aspect
    types are identified by their name in {!type_names} or by its index ("type index", 0 … 13).
    Records use the field names of the JavaScript API, so the same values serve both. *)

(** {1 Absent values} *)

type 'a nullable
(** A value or JavaScript [null]. OCaml has no literal for [null], so the functions that can
    return an absent value take the sentinel standing for it as their first argument, named
    [null] below: from JavaScript the binding passes [null]; in native code pass any freshly
    allocated value, e.g. [Obj.repr (ref 0)], and use the same one to test results with
    {!is_null}. A value that is not null has the representation of ['a]. *)

val is_null : Obj.t -> 'a nullable -> bool
(** [is_null null x]: [x] is the sentinel [null]. *)

(** {1 Aspect types}

    The tables below are indexed by type index, in the order conjunction, sextile, square,
    trine, opposition (the five major aspects), semi-sextile, semi-square, quintile,
    sesquiquadrate, biquintile, quincunx, septile, novile, decile. *)

val type_names : string array
(** Type names: ["conjunction"], ["sextile"], …, ["semi-sextile"], …, ["decile"]. *)

val type_index : string -> int
(** [type_index name] is the type index of [name] in {!type_names}, or [-1]. *)

val display_names : string array
(** Capitalised names, e.g. ["Semi-sextile"]. *)

val symbols : string array
(** Glyphs, e.g. ["☌"], or letters ([Q], [bQ], [S], [N], [D]) where Unicode has none. *)

val angles : float array
(** Exact angles in degrees, 0 … 180. The septile is the double nearest 360/7. *)

val harmonics : float array
(** Harmonic [n] of each type: its angle is a multiple of [360 / n] (1 for the conjunction). *)

val default_orbs : float array
(** Default orbs in degrees: 8 for conjunction, trine and opposition, 7 square, 6 sextile, 3
    quincunx, 2 for the other minor aspects, 1 for septile, novile and decile. *)

val natures : string array
(** ["harmonious"], ["dynamic"] or ["neutral"]. *)

val sign_separations : int -> int array
(** [sign_separations t] is the sign distances (0 … 11, ascending) at which an aspect of type
    index [t] is in sign; at any other distance it is out of sign. *)

type definition = {
  type_ : string; [@mel.as "type"]
  angle : float;
  symbol : string;
  defaultOrb : float;
  classification : string;
  nature : string;
  name : string;
  harmonic : float;
}
(** The description of one aspect type. Not built by this module: construct the fourteen rows,
    indexed by type index, to pass to {!find_matching_aspect} and {!find_all_matching_aspects}.
*)

(** {1 Angles} *)

val norm : float -> float
(** [norm l] is [l] reduced to [\[0, 360)], exactly. *)

val angular_separation : float -> float -> float
(** [angular_separation a b] is the shorter arc between longitudes [a] and [b], in [[0, 180]];
    below 1e-4° it is 0. *)

val signed_angle : float -> float -> float
(** [signed_angle a b] is [b − a] reduced to [(-180, 180\]]; below 1e-4° in magnitude it is 0.
*)

val angles_are_equal : float -> float -> float -> bool
(** [angles_are_equal a b eps]: [angular_separation a b < eps]. *)

val midpoint : float -> float -> float
(** [midpoint a b] is the midpoint of the shorter arc from [a] to [b], in [\[0, 360)]. *)

val sign_index : float -> int
(** [sign_index l] is the sign index 0 … 11 of longitude [l]. *)

val sign_separation : float -> float -> int
(** [sign_separation a b] is the forward distance 0 … 11 from the sign of [a] to the sign of
    [b]. *)

val is_out_of_sign : float -> float -> string -> bool
(** [is_out_of_sign a b name]: an aspect of type [name] between longitudes [a] and [b] would be
    out of sign (see {!sign_separations}). [false] for an unknown type name. *)

(** {1 Orbs and strength} *)

val calculate_strength : float -> float -> float
(** [calculate_strength deviation orb] falls linearly from 100 at [deviation = 0] to 0 at
    [|deviation| >= orb], rounded half up to an integer. With [orb <= 0] it is 100 for an exact
    aspect, else 0. *)

val is_within_orb : float -> float -> float -> bool
(** [is_within_orb separation angle orb]: [|separation − angle| <= orb]. *)

val apply_out_of_sign_penalty : float -> bool -> float -> float
(** [apply_out_of_sign_penalty strength out_of_sign penalty] is [strength × (1 − penalty)]
    rounded half up when [out_of_sign] and [penalty > 0] ([penalty] capped at 1), else
    [strength]. *)

(** {1 Detection} *)

type body = { name : string; longitude : float; longitudeSpeed : float option }
(** A body to aspect: a name, its ecliptic longitude in degrees and, to tell applying from
    separating, its speed in longitude in degrees per day (negative when retrograde). *)

type orbs = {
  conjunction : float option;
  sextile : float option;
  square : float option;
  trine : float option;
  opposition : float option;
  semiSextile : float option; [@mel.as "semi-sextile"]
  semiSquare : float option; [@mel.as "semi-square"]
  quintile : float option;
  sesquiquadrate : float option;
  biquintile : float option;
  quincunx : float option;
  septile : float option;
  novile : float option;
  decile : float option;
}
(** Orbs in degrees overriding {!default_orbs}, per type; [None] keeps the default. *)

type config = {
  aspectTypes : string array option;
      (** type names to look for; default the five major aspects; unknown names are skipped *)
  orbs : orbs option;  (** default {!default_orbs} *)
  includeOutOfSign : bool option;  (** keep out-of-sign aspects; default [true] *)
  outOfSignPenalty : float option;
      (** fraction of the strength removed from out-of-sign aspects; default 0 *)
  minimumStrength : float option;  (** drop aspects weaker than this; default 0 *)
  includeApplying : bool option;  (** compute [isApplying]; default [true] *)
}
(** Detection options. A [None] config, or a [None] field, takes the default. *)

type aspect = {
  body1 : string;
  body2 : string;
  type_ : string; [@mel.as "type"]  (** an entry of {!type_names} *)
  angle : float;  (** the exact angle of the type *)
  separation : float;  (** shorter arc, [[0, 180]] *)
  deviation : float;  (** [|separation − angle|] *)
  orb : float;  (** the orb applied *)
  strength : float;  (** see {!calculate_strength}, after any out-of-sign penalty *)
  isApplying : bool nullable;
      (** the deviation is shrinking at this instant; null without both speeds or when
          [includeApplying] is [false] *)
  isOutOfSign : bool;
  symbol : string;
}
(** A detected aspect between two bodies. *)

val get_orb : int -> config option -> float
(** [get_orb t config] is the orb of type index [t]: the override in [config], else the default.
*)

val detect_aspect : Obj.t -> body -> body -> config option -> aspect nullable
(** [detect_aspect null b1 b2 config] is the aspect between [b1] and [b2]: of the requested
    types within orb, the one of least deviation (the first requested on a tie). [null] when
    there is none or when the config's filters reject it. *)

val find_all_aspects : Obj.t -> body array -> config option -> aspect array
(** [find_all_aspects null bodies config] is {!detect_aspect} on every unordered pair [(i, j)],
    [i < j], strongest first (stable: pair order on equal strength). *)

type matching = { aspect : definition; deviation : float }
(** A matching aspect type and its deviation. *)

val find_matching_aspect :
  Obj.t -> definition array -> float -> config option -> matching nullable
(** [find_matching_aspect null defs separation config] is the requested type of least deviation
    from [separation] (degrees) within its orb, as its row of [defs] (indexed by type index), or
    [null]. *)

val find_all_matching_aspects : definition array -> float -> config option -> matching array
(** [find_all_matching_aspects defs separation config] is every requested type within orb of
    [separation], by increasing deviation (stable). *)

(** {1 Lists of aspects} *)

val aspect_counts : aspect array -> int array
(** Number of aspects of each type, by type index (length 14). *)

val filter_by_type : aspect array -> string array -> aspect array
(** [filter_by_type aspects names]: the aspects whose type is in [names], in order. *)

val filter_by_body : aspect array -> string -> aspect array
(** [filter_by_body aspects name]: the aspects involving body [name], in order. *)

val strongest_index : aspect array -> string -> int
(** [strongest_index aspects name] is the index of the first aspect involving body [name] (the
    strongest, when [aspects] are sorted strongest first), or [-1]. *)

val format_aspect : Obj.t -> aspect -> string
(** [format_aspect null a] is e.g. ["Sun □ Moon (2°30', 69%, applying, out-of-sign)"]: the
    deviation in degrees and minutes, the strength, then "applying" or "separating" unless
    [isApplying] is [null], and "out-of-sign" when it applies. *)

(** {1 Patterns} *)

type pattern = {
  type_ : string; [@mel.as "type"]  (** an entry of {!pattern_names} *)
  bodies : string array;
  aspects : aspect array;  (** the aspects forming it *)
  description : string;
}
(** A pattern formed by several aspects. *)

val pattern_names : string array
(** [[| "T-Square"; "Grand Trine"; "Grand Cross"; "Yod"; "Kite"; "Mystic Rectangle"; "Stellium"
     |]], the pattern type index order. *)

val detect_t_square : aspect array -> pattern array
(** An opposition with squares from both ends to a third body (the apex). *)

val detect_grand_trine : aspect array -> pattern array
(** Three bodies pairwise in trine. *)

val detect_grand_cross : aspect array -> pattern array
(** Two oppositions between four distinct bodies, with all four squares. *)

val detect_yod : aspect array -> pattern array
(** A sextile with quincunxes from both ends to a third body (the apex). *)

val detect_kite : aspect array -> pattern array
(** A grand trine with a fourth body opposite one vertex and sextile to the other two. *)

val detect_mystic_rectangle : aspect array -> pattern array
(** Two oppositions between four distinct bodies, joined by two trines and two sextiles. *)

val detect_stellium : aspect array -> pattern array
(** Three or more bodies connected by conjunctions. *)

val find_patterns : aspect array -> pattern array
(** Every pattern: grand crosses, kites, mystic rectangles, grand trines, T-squares, yods,
    stelliums, in that order. *)

val pattern_counts : pattern array -> int array
(** Number of patterns of each type, by index into {!pattern_names} (length 7). *)

val format_pattern : pattern -> string
(** [format_pattern p] is e.g. ["Grand Trine: Sun - Moon - Mars"]. *)

(**/**)

val type_keys : string array
val pattern_keys : string array
val multiples : float array
val fold_sep : float -> float -> float
val signed_norm : float -> float -> float
val out_of_sign_signs : int -> int -> int -> bool
val round_half_up : float -> float
val applying : float -> float -> float -> bool
val table_of : string array -> config option -> float array
val major_types : string array
val major_table : float array
