type birth = { calendar : Time.calendar; timezone : float; latitude : float; longitude : float }
type mode = [ `mean | `true_ | `both | `off ]

type options = {
  system : Houses.system;
  chiron : bool;
  asteroids : bool;
  nodes : mode;
  lilith : mode;
  lots : bool;
  patterns : bool;
  aspects : Aspects.config;
}

type placement = { zodiac : Zodiac.position; house : int }

type planet = {
  body : Ephemeris.body;
  name : string;
  place : placement;
  position : Ephemeris.position;
  dignity : Zodiac.dignity option;
}

type point = { name : string; model : string; place : placement; speed : float }
type lot = { name : string; formula : string; place : placement }
type cusp = { place : Zodiac.position; house : int; size : float }

type angles = {
  ascendant : Zodiac.position;
  midheaven : Zodiac.position;
  descendant : Zodiac.position;
  imum_coeli : Zodiac.position; [@mel.as "imumCoeli"]
}

type elements = {
  fire : string array;
  earth : string array;
  air : string array;
  water : string array;
}

type modalities = {
  cardinal : string array;
  fixed : string array;
  mutable_ : string array; [@mel.as "mutable"]
}

type quadrants = {
  first : string array;
  second : string array;
  third : string array;
  fourth : string array;
}

type dignified = {
  domicile : string array;
  exalted : string array;
  detriment : string array;
  fall : string array;
  peregrine : string array;
}

type hemispheres = { north : int; south : int; east : int; west : int }
type polarity = { positive : int; negative : int }

type summary = {
  elements : elements;
  modalities : modalities;
  quadrants : quadrants;
  dignified : dignified;
  hemispheres : hemispheres;
  polarity : polarity;
  retrograde : string array;
  patterns : string array;
}

type 'index chart = {
  birth : birth;
  options : options;
  instant : Time.instant;
  utc : Time.calendar;
  gmst : float;
  lst : float;
  obliquity : float;
  centuries : float;
  day : bool;
  division : Houses.division;
  cusps : cusp array;
  angles : angles;
  planets : planet array;
  nodes : point array;
  lilith : point array;
  lots : lot array;
  aspects : Aspects.aspect array;
  index : 'index;
  patterns : Aspects.pattern array;
  summary : summary;
}

type t = Aspects.index chart

val defaults : options
val invalid_field : birth -> string option
val available_systems : ?tt:Time.tt -> float -> Houses.system array

val calculate : ?options:options -> ?delta_t_seconds:float -> birth -> t
(** A civil birth uses the supplied offset east of UTC in hours. TT drives positions and
    obliquity, UT drives rotation. Sect uses the topocentric Sun's centre above the geometric
    horizon, without atmospheric refraction. *)
