type calendar = {
  year : int;
  month : int;
  day : int;
  hour : float;
  minute : float;
  second : float;
}
(** Shared calendar checks. Both bindings supply the number formatter of their language when
    rendering diagnostics. *)

val is_leap_year : int -> bool
val days_in_month : int -> int -> int
val is_valid_date : int -> int -> int -> bool
val is_valid_time : float -> float -> float -> bool
val month_name : int -> string

val iter_fields :
  integer:(('a -> string -> int -> unit)[@u]) ->
  decimal:(('a -> string -> float -> unit)[@u]) ->
  offset:(('a -> string -> float -> string -> unit)[@u]) ->
  text:(('a -> string -> unit)[@u]) ->
  'a ->
  int ->
  int ->
  int ->
  float ->
  float ->
  float ->
  float ->
  unit

val iter_errors :
  integer:(('a -> string -> int -> unit)[@u]) ->
  decimal:(('a -> string -> float -> unit)[@u]) ->
  offset:(('a -> string -> float -> string -> unit)[@u]) ->
  'a ->
  float ->
  calendar ->
  unit
