val planet_positions :
  ?include_speed:bool ->
  ?include_nutation:bool ->
  Ephemeris.body array ->
  Time.ut ->
  Ephemeris.position array

type lots = { fortune : float; spirit : float }

val lots : ascendant:float -> sun:float -> moon:float -> day:bool -> lots

type placement = {
  body : Ephemeris.body;
  position : Ephemeris.position;
  sign : string;
  degree : float;
  house : int;
}

type snapshot = {
  houses : Houses.division;
  tt : Time.tt;
  angles : Houses.angles;
  planets : placement array;
  lots : lots;
}

val snapshot : ?system:Houses.system -> latitude:float -> longitude:float -> Time.ut -> snapshot
val aspects : Aspects.config -> snapshot -> Aspects.aspect array

val body_house : Houses.division -> Ephemeris.body -> Time.tt -> int
val house_change : Houses.division -> previous:float -> current:float -> (int * int) option
type natal_point = {name:string; longitude:float; role:[ `angle | `luminary | `ordinary ]}
val aspects_at : ?config:Aspects.config -> Ephemeris.body array -> natal_point array -> Time.tt -> Aspects.aspect array

type transit_placement = { body : Ephemeris.body; position : Ephemeris.position; house : int }
type transits = { tt : Time.tt; moving : transit_placement array; aspects : Aspects.aspect array }

val transits_at : ?bodies:Ephemeris.body array -> ?config:Aspects.config -> Natal.t -> Time.tt -> transits
(** Moving bodies in natal houses, matched against fixed natal planets, nodes, ASC and MC.
    Aspect body1 is moving and body2 is natal. The default moving set is Sun and Mercury–Pluto. *)
