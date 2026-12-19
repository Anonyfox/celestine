(** Events on apparent geocentric ecliptic longitudes of date, and on the sky of an observer:
    stations, sign ingresses, seasons, lunar phases, aspect times, the void-of-course Moon, rise,
    set and culmination, ascendant sign changes, the Moon's phase.

    Spec: [Spec.Events] (formal/Spec/Events.lean), on the kernels of {!Search} ([Spec.Search]) and
    the positions of {!Ephemeris}. Longitudes and angles in degrees. Every time argument and result
    is a TT Julian Date ([Delta_t.to_ut] gives UT1).

    [~nutation:false] reads longitudes in the mean equinox of date, [true] in the true equinox.

    Every search is complete on its window: every crossing given the per-body curvature bound
    M ≥ |λ″| (1.5× the maximum measured on this model over 1000–3000) and the rate error
    ([Spec.Search.safe_step]), every station given the station step (0.8× the smallest gap
    measured). Each event is reported within 1e-8 day of the modelled event. Results are
    {!Search.events}: times sorted, with directions and target indices. A non-finite or
    reversed window raises {!Search.Bad_input} ({!void_of_course} pads its window by 4 days
    first). *)

(** {1 Longitude events} *)

(** [ingresses b t0 t1 ~nutation]: sign ingresses of [b] in \[[t0], [t1]\], crossings of its
    longitude with 30k. [targets] is the sign k (0 Aries … 11 Pisces) whose start is crossed:
    entered with direction +1, left back into sign k − 1 with direction −1 (retrograde). *)
val ingresses : Ephemeris.body -> float -> float -> nutation:bool -> Search.events

(** [seasons t0 t1]: equinoxes and solstices, the Sun's longitude in the true equinox of date at
    0, 90, 180, 270° ([targets] 0–3: March equinox, June solstice, September equinox, December
    solstice). *)
val seasons : float -> float -> Search.events

(** [lunar_phases t0 t1 angles ~nutation]: times λ☾ − λ☉ reaches one of [angles] (sorted,
    distinct, in \[0, 360); 0 new moon, 90 first quarter, 180 full, 270 last quarter). [targets]
    index [angles].

    @raise Search.Bad_input if [angles] is not sorted, distinct and in \[0, 360). *)
val lunar_phases : float -> float -> float array -> nutation:bool -> Search.events

(** [aspects a b fixed t0 t1 targets ~nutation]: exact aspects, times λ_a − λ_b (with [b = None],
    λ_a − [fixed]) reaches one of [targets] (sorted, distinct, in \[0, 360); an aspect φ is the
    pair φ, 360 − φ) ([Spec.Events.difference_bound]). [targets] index [targets].

    @raise Search.Bad_input if [targets] is not sorted, distinct and in \[0, 360). *)
val aspects :
  Ephemeris.body ->
  Ephemeris.body option ->
  float ->
  float ->
  float ->
  float array ->
  nutation:bool ->
  Search.events

(** [stations b t0 t1 ~nutation]: sign changes of the longitude's rate ([Spec.Search.station_kind]):
    direction −1 a retrograde station (a maximum of λ), +1 a direct one; [values] the longitude at
    the station.

    Raises [Invalid_argument] for bodies without stations: the Sun, the Moon, the mean points, and
    the true node and true Lilith (whose speed flickers through zero within hours). *)
val stations : Ephemeris.body -> float -> float -> nutation:bool -> Search.events

(** A void-of-course period of the Moon. *)
type void = {
  v_start : float;
  v_end : float;
  v_sign : int;
  v_body : int;  (** index in Ephemeris.bodies of the last aspect's partner, −1 if none *)
  v_angle : float;  (** the last aspect's separation (0–180°) *)
  v_time : float;  (** the last aspect's time, NaN if none *)
}

(** [void_of_course t0 t1 partners ~nutation]: void-of-course Moon periods overlapping
    \[[t0], [t1]\] (unclipped), in time order: from the Moon's last exact Ptolemaic aspect
    (0, 60, 90, 120, 180°) to one of [partners] within a sign until its next ingress; with no
    aspect the whole stay in the sign is void. [v_sign] is the sign (0–11) the Moon is in,
    [v_end] the ingress that ends it. *)
val void_of_course : float -> float -> Ephemeris.body array -> nutation:bool -> void array

(** {1 Observer events} *)

(** [rise_set b ob h t0 t1]: rise (direction +1) and set (−1) of [b] for observer [ob]: the
    topocentric apparent centre crosses the altitude of horizon [h] ([Observe.horizon_altitude];
    the standard horizon follows the upper limb with 34′ refraction). Circumpolar or never-rising
    stretches have none. *)
val rise_set : Ephemeris.body -> Observe.observer -> Observe.horizon -> float -> float -> Search.events

(** [culminations b ob t0 t1]: upper (target 0) and lower (target 1) culminations of [b] for [ob]:
    the topocentric hour angle crosses 0° and 180°. *)
val culminations : Ephemeris.body -> Observe.observer -> float -> float -> Search.events

(** [ascendant_signs t0 t1 lat east ~nutation]: times the ascendant enters each sign in
    \[[t0], [t1]\] for geodetic latitude [lat] (|lat| < 66°, below the polar circles) and east
    longitude [east] (degrees): [(times, signs, start)] with [times] sorted, [signs.(i)] the sign
    (0–11) entered at [times.(i)], and [start] the ascendant's sign at [t0]. *)
val ascendant_signs : float -> float -> float -> float -> nutation:bool -> float array * int array * int

(** The Moon's phase. *)
type moon_phase = {
  m_elongation : float; [@mel.as "elongation"]
  m_phase_angle : float; [@mel.as "phaseAngle"]
  m_illumination : float; [@mel.as "illumination"]
}

(** [moon_phase ?observer jd]: λ☾ − λ☉ in \[0, 360) (the lunation's clock; topocentric with
    [observer]), the phase angle (degrees) and the illuminated fraction (0–1)
    ([Spec.Observe.illuminated_bounds]). *)
val moon_phase : ?observer:Observe.observer -> float -> moon_phase

(**/**)

val nutation_curvature : float
val curvature_of : Ephemeris.body -> nutation:bool -> float
val longitude : Ephemeris.body -> nutation:bool -> float -> Search.sample -> unit
val horizon_value : Ephemeris.body -> Observe.observer -> Observe.horizon -> float -> Search.sample -> unit
val horizon_curvature : float
val ingresses_at : int -> float -> float -> bool -> Search.events
val stations_at : int -> float -> float -> bool -> Search.events
val seasons_at : float -> float -> Search.events
val lunar_phases_at : float -> float -> float array -> bool -> Search.events
val aspects_at : int -> int -> float -> float -> float -> float array -> bool -> Search.events
val void_at : float -> float -> int array -> bool -> void array
val to_ut : float -> float
val rise_set_at : int -> float -> float -> float -> int -> float -> float -> float -> Search.events
val culminations_at : int -> float -> float -> float -> float -> float -> Search.events
val to_tt : float -> float
val ascendant_signs_at : float -> float -> float -> float -> bool -> float array * int array * int
val moon_phase_at : float -> bool -> float -> float -> float -> moon_phase
