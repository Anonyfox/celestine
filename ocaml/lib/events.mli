type event = {
  jd : Time.tt;
  jd_ut : Time.ut; [@mel.as "jdUT"]
  target : float;
  retrograde : bool;
}
(** Target is the crossed longitude or relative angle, in degrees. For stations it is the body's
    longitude. For a station, retrograde describes the motion after the event. For an angular
    crossing it describes the crossing direction and is false for a stationary touch. *)

val crossings :
  ?include_nutation:bool ->
  ?relative_to:Ephemeris.body ->
  Ephemeris.body ->
  float array ->
  Time.tt ->
  Time.tt ->
  event array

val stations : ?include_nutation:bool -> Ephemeris.body -> Time.tt -> Time.tt -> event array
val ingresses : ?include_nutation:bool -> Ephemeris.body -> Time.tt -> Time.tt -> event array
val lunar_phases : Time.tt -> Time.tt -> event array
val seasons : Time.tt -> Time.tt -> event array

type phase_name =
  [ `New
  | `WaxingCrescent
  | `FirstQuarter
  | `WaxingGibbous
  | `Full
  | `WaningGibbous
  | `LastQuarter
  | `WaningCrescent ]

val phase_name : Time.tt -> phase_name

type target = Fixed of float | Body of Ephemeris.body

val fixed : float -> target
val moving : Ephemeris.body -> target

type query = { body : Ephemeris.body; target_point : target; angle : float; orb : float }

type pass = {
  query_index : int; [@mel.as "queryIndex"]
  start_tt : Time.tt; [@mel.as "start"]
  end_tt : Time.tt; [@mel.as "end"]
  exact : event array;
}

val aspect_times : ?include_nutation:bool -> query -> Time.tt -> Time.tt -> event array
(** Half-open TT interval. Retrograde on a relative crossing refers to relative longitude. *)

val aspect_passes : ?include_nutation:bool -> query array -> Time.tt -> Time.tt -> pass array

type house_ingress = {
  at : event;
  from_house : int; [@mel.as "fromHouse"]
  to_house : int; [@mel.as "toHouse"]
}

val house_ingresses :
  ?include_nutation:bool ->
  Houses.division ->
  Ephemeris.body ->
  Time.tt ->
  Time.tt ->
  house_ingress array

type retrograde_period = {
  begins : event;
  ends : event;
  shadow_start : Time.tt option; [@mel.as "shadowStart"]
  shadow_end : Time.tt option; [@mel.as "shadowEnd"]
}

val retrograde_periods :
  ?include_nutation:bool -> Ephemeris.body -> Time.tt -> Time.tt -> retrograde_period array

type progressed_ingress = {
  target_ut : Time.ut; [@mel.as "targetUT"]
  symbolic_tt : Time.tt; [@mel.as "symbolicTT"]
  retrograde : bool;
  sign : int;
}

type progressed_lunar_phase = {
  target_ut : Time.ut; [@mel.as "targetUT"]
  symbolic_tt : Time.tt; [@mel.as "symbolicTT"]
  retrograde : bool;
  angle : float;
}

val progressed_ingresses : Progressions.method_ -> Time.ut -> Ephemeris.body -> Time.ut -> Time.ut -> progressed_ingress array
val progressed_lunar_phases : Progressions.method_ -> Time.ut -> Time.ut -> Time.ut -> progressed_lunar_phase array

type progressed_hit = {
  target_ut : Time.ut; [@mel.as "targetUT"]
  symbolic_tt : Time.tt; [@mel.as "symbolicTT"]
  retrograde : bool;
}

val progressed_aspect_times :
  Progressions.method_ -> Time.ut -> query -> Time.ut -> Time.ut -> progressed_hit array

type sign_span = { sign : int; start : Time.tt; finish : Time.tt [@mel.as "end"] }

type sign_report = {
  body : Ephemeris.body;
  start_sign : int; [@mel.as "startSign"]
  end_sign : int; [@mel.as "endSign"]
  ingresses : event array;
  spans : sign_span array;
}

type lunar_aspect = { body : Ephemeris.body; angle : float; jd : Time.tt }

type void_period = {
  sign : int;
  start : Time.tt;
  finish : Time.tt; [@mel.as "end"]
  last_aspect : lunar_aspect option; [@mel.as "lastAspect"]
}

val signs_during :
  ?include_nutation:bool ->
  ?bodies:Ephemeris.body array ->
  Time.tt ->
  Time.tt ->
  sign_report array
(** Inclusive ingress list and instantaneous endpoint signs. Spans partition the window; a
    shared boundary belongs to its following span. Signs are zero-based. *)

val ascendant_signs :
  ?include_nutation:bool ->
  latitude:float ->
  longitude:float ->
  Time.tt ->
  Time.tt ->
  sign_span array
(** Ascendant signs for an east-positive observer. Rejects a horizon that can be tangent
    to the ecliptic (absolute latitude plus mean obliquity at least 90 degrees). *)

val void_of_course_moon :
  ?include_nutation:bool ->
  ?bodies:Ephemeris.body array ->
  Time.tt ->
  Time.tt ->
  void_period array
(** Unclipped complete periods overlapping the inclusive window. The default partners are
    Sun, Mercury, Venus, Mars, Jupiter and Saturn. An empty set makes each entire stay void. *)

type retrograde_phase = [ `pre_shadow | `retrograde | `post_shadow | `outside | `unknown ]

type retrograde_progress = {
  period : retrograde_period;
  phase : retrograde_phase;
  midpoint_tt : Time.tt; [@mel.as "midpointTT"]
  midpoint_ut : Time.ut; [@mel.as "midpointUT"]
  percent_done : float; [@mel.as "percentDone"]
}

val retrograde_progress : retrograde_period -> Time.tt -> retrograde_progress
(** Both stations belong to retrograde. Each observed shadow endpoint belongs to its
    shadow. If the relevant endpoint was not observed, that side is unknown. Percentage
    measures elapsed station-to-station TT and is clamped to [0,100]. *)

val retrograde_progress_at :
  ?include_nutation:bool -> ?start:Time.tt -> ?stop:Time.tt ->
  Ephemeris.body -> Time.tt -> retrograde_progress option
(** Within the search window, select an active station pair first, then an observed
    shadow, then the earliest upcoming pair. Defaults to 1000 days on either side of the queried TT, rounded
    outward to the station sampling grid. Both stations must be in the window. *)

type 'kind horizon_event = { jd : Time.tt; jd_ut : Time.ut [@mel.as "jdUT"]; kind : 'kind }
type altitude_report = {
  events : [ `rise | `set | `touch ] horizon_event array;
  initial : [ `above | `below | `on ];
}

val altitude_crossings :
  Ephemeris.body -> Frames.observer -> Time.tt -> Time.tt -> Ephemeris.horizon -> altitude_report
(** Topocentric crossings and stationary contacts in [start,stop), with state at start.
    An empty window still reports its initial state. *)

val meridian_passages :
  Ephemeris.body -> Frames.observer -> Time.tt -> Time.tt -> [ `upper | `lower ] horizon_event array
(** Hour angle zero or 180° in [start,stop). At the poles longitude defines the meridian. *)
type approach = { jd : Time.tt; jd_ut : Time.ut; [@mel.as "jdUT"] separation : float }

type contact_kind =
  [ `externalIngress | `internalIngress | `closest | `internalEgress | `externalEgress
  | `externalGraze | `internalGraze ]

type occultation = {
  kind : contact_kind;
  jd : Time.tt;
  jd_ut : Time.ut; [@mel.as "jdUT"]
  separation : float;
  altitude : float;
}

val closest_approaches : ?observer:Frames.observer -> Ephemeris.body -> Ephemeris.body -> Time.tt -> Time.tt -> approach array
val lunar_occultations : Ephemeris.body -> Frames.observer -> Time.tt -> Time.tt -> occultation array
(** All event instants in [start, stop), including contacts for encounters whose
    minimum lies outside the window. Altitude is the geometric target-centre altitude. *)

val progressed_angle_ingresses : Progressions.method_ -> Time.ut -> Progressions.angle_method ->
  Houses.axis -> latitude:float -> longitude:float -> Time.ut -> Time.ut -> progressed_ingress array
val progressed_angle_aspects : Progressions.method_ -> Time.ut -> Progressions.angle_method ->
  Houses.axis -> latitude:float -> longitude:float -> natal:float -> angle:float ->
  Time.ut -> Time.ut -> progressed_hit array
