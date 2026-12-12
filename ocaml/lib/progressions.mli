type method_ = [ `Secondary | `Minor | `Tertiary | `SolarArc ]

type placement = {
  body : Ephemeris.body;
  longitude : float;
  natal_longitude : float; [@mel.as "natalLongitude"]
  degrees_per_symbolic_day : float; [@mel.as "degreesPerSymbolicDay"]
  degrees_per_target_day : float; [@mel.as "degreesPerTargetDay"]
  is_retrograde : bool; [@mel.as "isRetrograde"]
  was_retrograde : bool; [@mel.as "wasRetrograde"]
}

type angle_method = [ `solar_arc | `symbolic_time ]

type chart_planet = {
  position : placement;
  zodiac : Zodiac.position;
  natal_house : int; [@mel.as "natalHouse"]
}

type chart = {
  method_ : method_; [@mel.as "method"]
  angle_method : angle_method; [@mel.as "angleMethod"]
  birth_ut : Time.ut; [@mel.as "birthUT"]
  target_ut : Time.ut; [@mel.as "targetUT"]
  symbolic_ut : Time.ut; [@mel.as "symbolicUT"]
  symbolic_tt : Time.tt; [@mel.as "symbolicTT"]
  solar_arc : float; [@mel.as "solarArc"]
  angles : Houses.angles;
  natal_houses : Houses.division; [@mel.as "natalHouses"]
  planets : chart_planet array;
  moon_phase : Ephemeris.phase; [@mel.as "moonPhase"]
  natal_aspects : Aspects.aspect array; [@mel.as "natalAspects"]
  progressed_aspects : Aspects.aspect array; [@mel.as "progressedAspects"]
}

val default_bodies : unit -> Ephemeris.body array
val symbolic_date : method_ -> Time.ut -> Time.ut -> Time.ut
val target_date : method_ -> Time.ut -> Time.ut -> Time.ut
val positions : method_ -> Time.ut -> Time.ut -> Ephemeris.body array -> placement array
val lunar_phase : method_ -> Time.ut -> Time.ut -> Ephemeris.phase
val base_orb : Aspects.kind -> float

val aspects_at :
  ?config:Aspects.config ->
  within:bool ->
  method_ ->
  Time.ut ->
  Time.ut ->
  Ephemeris.body array ->
  Aspects.aspect array

val prepare :
  ?config:Aspects.config ->
  angle_method:angle_method ->
  system:Houses.system ->
  latitude:float ->
  longitude:float ->
  method_ ->
  Time.ut ->
  Ephemeris.body array ->
  Time.ut ->
  chart

val chart :
  ?config:Aspects.config ->
  angle_method:angle_method ->
  system:Houses.system ->
  latitude:float ->
  longitude:float ->
  method_ ->
  Time.ut ->
  Time.ut ->
  Ephemeris.body array ->
  chart
