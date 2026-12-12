val sign : float -> int
val sign_name : float -> string
val degree_in_sign : float -> float

type planet =
  [ `Sun | `Moon | `Mercury | `Venus | `Mars | `Jupiter | `Saturn | `Uranus | `Neptune | `Pluto ]

type info = {
  sign : int;
  name : string;
  symbol : string;
  element : [ `Fire | `Earth | `Air | `Water ];
  modality : [ `Cardinal | `Fixed | `Mutable ];
  polarity : [ `Positive | `Negative ];
  ruler : planet;
  traditional_ruler : planet; [@mel.as "traditionalRuler"]
  modern_ruler : planet option; [@mel.as "modernRuler"]
  start_degree : int; [@mel.as "startDegree"]
  end_degree : int; [@mel.as "endDegree"]
}

val info : int -> info

type position = {
  sign : int;
  sign_name : string; [@mel.as "signName"]
  longitude : float;
  degree_in_sign : float; [@mel.as "degreeInSign"]
  degree : int;
  minute : int;
  second : int;
  formatted : string;
}

val position : float -> position

val format :
  ?seconds:bool -> ?with_sign:bool -> ?symbol:bool -> ?decimal:bool -> position -> string

type dignity = {
  planet : planet;
  sign : int;
  state : [ `Domicile | `Exaltation | `Detriment | `Fall | `Peregrine ];
  strength : int;
  description : string;
  exaltation_degree : int option; [@mel.as "exaltationDegree"]
}

val dignity : ?degree:float -> planet -> int -> dignity
val is_ruler : planet -> int -> bool
val is_exalted : planet -> int -> bool
val is_detriment : planet -> int -> bool
val is_fall : planet -> int -> bool
val exaltation : planet -> (int * int) option
val planet_symbol : planet -> string
val dignity_strength : [ `Domicile | `Exaltation | `Detriment | `Fall | `Peregrine ] -> int
