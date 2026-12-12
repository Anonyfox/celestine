type kind =
  | Conjunction
  | Sextile
  | Square
  | Trine
  | Opposition
  | Semi_sextile
  | Semi_square
  | Quintile
  | Sesquiquadrate
  | Biquintile
  | Quincunx
  | Septile
  | Novile
  | Decile

type definition = {
  kind : kind;
  name : string;
  angle : float;
  symbol : string;
  default_orb : float; [@mel.as "defaultOrb"]
}

type body = {
  name : string;
  longitude : float;
  speed : float option; [@mel.as "longitudeSpeed"]
}

type aspect = {
  body1 : string;
  body2 : string;
  kind : string; [@mel.as "type"]
  angle : float;
  separation : float;
  deviation : float;
  orb : float;
  strength : int;
  applying : bool option; [@mel.as "isApplying"]
  out_of_sign : bool; [@mel.as "isOutOfSign"]
  symbol : string;
}

type config

val definition : kind -> definition
val catalogue : unit -> definition array

val config :
  ?types:kind array ->
  ?orb:(kind -> float) ->
  ?include_out_of_sign:bool ->
  ?penalty:float ->
  ?minimum:int ->
  ?include_applying:bool ->
  unit ->
  config

val default : config
val detect : config -> body -> body -> aspect option
val within : config -> body array -> aspect array
val between : config -> body array -> body array -> aspect array

val between_with_bonus :
  config -> body array -> body array -> (int -> int -> float) -> aspect array

type pattern_kind =
  [ `GrandCross | `Kite | `MysticRectangle | `GrandTrine | `TSquare | `Yod | `Stellium ]

type pattern = {
  pattern_type : string; [@mel.as "type"]
  bodies : string array;
  aspects : aspect array;
  description : string;
}

val pattern_name : pattern_kind -> string

val patterns : ?only:pattern_kind -> aspect array -> pattern array
(** Detect one family, or all seven in stable family order. Evidence refers to the input
    records. *)

val signed_angle : float -> float -> float
(** Shortest directed arc in degrees. An exact tie is +180. *)

val separation : float -> float -> float
val midpoint : float -> float -> float

type index = {
  by_body : (string * aspect array) array; [@mel.as "byBody"]
  by_type : (string * aspect array) array; [@mel.as "byType"]
}

val index : aspect array -> index
(** Groups in first-seen order, referring to the original aspect records. *)

type candidate = { rule : definition; deviation : float }

val matching : config -> float -> candidate array
(** All inclusive orb matches in ascending deviation. Ties keep configuration order. *)
