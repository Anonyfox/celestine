(** Progressions and directions: secondary, tertiary and minor progressions, solar-arc
    directions, and their events mapped back to the date of life.

    Spec: [Spec.Progressions] (formal/Spec/Progressions.lean). The progressed sky is the real sky at
    p(t) = b + (t − b)/k ([Spec.Progressions.prog]) for the natal moment b, with k the tropical
    year (secondary), the tropical month (tertiary) or their ratio (minor), derived from the mean
    arguments. Solar-arc directions move every natal longitude by A(t) = λ☉(p) − λ☉(b) (secondary
    p).

    [kind] selects the progression: 0 secondary, 1 tertiary, 2 minor, 3 solar arc (which reads the
    secondary sky). Degrees; every time argument and result is a TT Julian Date (real time unless
    stated). [~nutation] selects the mean ([false]) or true ([true]) equinox of date.

    Progressed events are the complete searches of {!Events} and {!Transits} on the progressed
    window, mapped back by [Spec.Progressions.progressed_inverse]; directed events are crossings of
    the progressed Sun with fixed levels ([Spec.Progressions.solar_arc_level]). *)

(** The tropical year in days. *)
val year_days : float

(** The tropical month in days. *)
val month_days : float

(** [rate kind]: real days per progressed day for [kind] (year, month, year/month; the year for
    solar arc). *)
val rate : int -> float

(** [prog b k t]: the progressed time b + (t − b)/k for natal moment [b] and rate [k] (days, from
    {!rate}). *)
val prog : float -> float -> float -> float

(** [arc body lb lq b q ~nutation]: the lifted arc λ(q) − λ(b) of [body], from its longitudes
    [lb] at [b] and [lq] at [q]: the signed difference plus 360° per net upward crossing of the
    natal place's opposite point between [b] and [q] ([Spec.Progressions.arc_lift]). *)
val arc : Ephemeris.body -> float -> float -> float -> float -> nutation:bool -> float

(** A progressed or directed state. *)
type state = {
  q : float;  (** progressed time *)
  solar_arc : float;  (** λ☉(q_secondary) − λ☉(b), lifted *)
  positions : Ephemeris.position array;  (** progressed (or directed) positions *)
  arcs : float array;  (** lifted arc of each body from its natal place *)
  natal_retrograde : bool array;
  asc : float;
  mc : float;
  ramc : float;
}

(** [state bs b t kind ramc_n eps_n lat meth ~nutation]: the progressed (kind 0–2) or directed
    (kind 3) state at real time [t] of bodies [bs] for a natal moment [b] with natal RAMC
    [ramc_n], obliquity [eps_n] and latitude [lat]. Directed positions are the natal ones moved by
    the solar arc, with zero speed. Angles ([asc], [mc], progressed [ramc]) by [meth]: 0 solar arc
    in longitude, 1 solar arc in right ascension, 2 Naibod (RAMC + the Sun's mean motion per
    progressed day). *)
val state :
  Ephemeris.body array -> float -> float -> int -> float -> float -> float -> int -> nutation:bool -> state

(** [ingresses body b kind t0 t1 ~nutation]: progressed sign ingresses ({!Events.ingresses}) of
    [body] for natal moment [b], over real times \[[t0], [t1]\]. *)
val ingresses : Ephemeris.body -> float -> int -> float -> float -> nutation:bool -> Search.events

(** [stations body b kind t0 t1 ~nutation]: progressed stations ({!Events.stations}).

    Raises [Invalid_argument] for bodies without stations. *)
val stations : Ephemeris.body -> float -> int -> float -> float -> nutation:bool -> Search.events

(** [lunar_phases b kind t0 t1 angles ~nutation]: progressed lunar phases
    ({!Events.lunar_phases}) at [angles] (sorted, distinct, in \[0, 360)). *)
val lunar_phases : float -> int -> float -> float -> float array -> nutation:bool -> Search.events

(** [passes body b kind points angles orbs t0 t1 ~nutation]: progressed-to-natal aspect passes
    ({!Transits.passes} on the progressed window, times mapped back). *)
val passes :
  Ephemeris.body ->
  float ->
  int ->
  float array ->
  float array ->
  float array ->
  float ->
  float ->
  nutation:bool ->
  Transits.pass array

(** [directed_passes b directed points angles orbs t0 t1 ~nutation]: solar-arc directed-to-natal
    aspect passes of directed natal longitudes [directed] against natal longitudes [points]
    (orbs as in {!Transits.passes}); a pass's point index is [i * Array.length points + j] for
    directed longitude i and natal point j. *)
val directed_passes :
  float ->
  float array ->
  float array ->
  float array ->
  float array ->
  float ->
  float ->
  nutation:bool ->
  Transits.pass array

(** [directed_ingresses b directed t0 t1 ~nutation]: solar-arc directed sign ingresses of the
    natal longitudes [directed], in time order:
    [| real time; index in [directed]; sign entered (0–11); direction |]. *)
val directed_ingresses : float -> float array -> float -> float -> nutation:bool -> float array array

(**/**)

val state_at :
  int array -> float -> float -> int -> float -> float -> float -> int -> bool -> state
val ingresses_at : int -> float -> int -> float -> float -> bool -> Search.events
val stations_at : int -> float -> int -> float -> float -> bool -> Search.events
val lunar_phases_at : float -> int -> float -> float -> float array -> bool -> Search.events
val passes_at :
  int ->
  float ->
  int ->
  float array ->
  float array ->
  float array ->
  float ->
  float ->
  bool ->
  Transits.pass array
val directed_passes_at :
  float -> float array -> float array -> float array -> float array -> float -> float -> bool -> Transits.pass array
val directed_ingresses_at : float -> float array -> float -> float -> bool -> float array array
val rate_at : int -> float
val prog_at : float -> int -> float -> float
