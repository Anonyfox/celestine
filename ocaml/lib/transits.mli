(** Transits: a moving body against fixed natal longitudes — snapshots, orb passes with their
    exact hits, house ingresses, retrograde periods with shadows, the next exact aspect.

    Spec: [Spec.Transits] (formal/Spec/Transits.lean), on the certified crossings of {!Search} and
    the positions of {!Ephemeris}. Longitudes, angles and orbs in degrees; every time argument and
    result is a TT Julian Date. [~nutation] selects the mean ([false]) or true ([true]) equinox of
    date, as in {!Events}.

    Searches are complete on their window: all levels of one body (every natal point, aspect,
    both orientations, both orb edges) go into one {!Search.crossings} sweep, which misses no
    crossing of any level ([Spec.Search.safe_step]); passes are assembled from the crossing
    directions alone ([Spec.Transits.band_after_crossing]). *)

(** An orb pass: a maximal stretch where the transiting body is within orb of an aspect to a
    natal point and that contains an exact hit. [enter] and [leave] are clipped to the search
    window; [exact] are the hits in time order, [exact_retrograde] whether each was made moving
    retrograde. *)
type pass = {
  point : int;  (** index of the natal longitude *)
  aspect : int;  (** index of the aspect angle *)
  enter : float;
  leave : float;
  exact : float array;
  exact_retrograde : bool array;
}

(** [passes b points angles orbs t0 t1 ~nutation]: orb passes of body [b] over natal longitudes
    [points] for aspect angles [angles] (0–180°) with orbs [orbs.(j * Array.length angles + k)] > 0
    for point j and aspect k: maximal stretches of \[[t0], [t1]\] where
    |sep − φ| ≤ orb, with sep ∈ \[0, 180\] the separation of λ and L, that contain an exact hit
    (λ − L = ±φ), sorted by first hit. *)
val passes :
  Ephemeris.body -> float array -> float array -> float array -> float -> float -> nutation:bool -> pass array

(** [snapshot lon speed points angles orbs]: transits at one instant, for a body at longitude
    [lon] with speed [speed] (°/day) against natal longitudes [points]: for each point with an
    aspect within orb ([orbs] laid out as in {!passes}), the best one (least deviation, first in
    [angles] order on ties), as [| point; aspect; separation; deviation; applying (1/0) |]
    ([Spec.Aspects.applying_iff]), in point order. *)
val snapshot : float -> float -> float array -> float array -> float array -> float array array

(** [house_ingresses b cusps t0 t1 ~nutation]: house ingresses of [b] over fixed [cusps] (12
    longitudes, house i from cusp i to cusp i + 1), one per crossing of a cusp in time order:
    [| time; house entered (1–12); house left; retrograde (1/0) |]. A direct crossing of cusp i
    enters house i; a retrograde one enters house i − 1. *)
val house_ingresses : Ephemeris.body -> float array -> float -> float -> nutation:bool -> float array array

(** A retrograde period with its shadow ([Spec.Transits.shadow]). *)
type period = {
  r_jd : float;  (** station retrograde *)
  r_lon : float;
  d_jd : float;  (** station direct *)
  d_lon : float;
  pre : float;  (** pre-shadow start: last time before [r_jd] at [d_lon] *)
  post : float;  (** post-shadow end: first time after [d_jd] at [r_lon] *)
}

(** [retrograde_periods b t0 t1 ~nutation]: retrograde periods of [b] overlapping \[[t0], [t1]\]
    (station retrograde ≤ [t1], station direct ≥ [t0]), in time order, with the stations'
    longitudes ([r_lon], [d_lon]) and the shadow; [pre] or [post] is NaN when not found.

    Raises [Invalid_argument] for bodies without stations (see {!Events.stations}). *)
val retrograde_periods : Ephemeris.body -> float -> float -> nutation:bool -> period array

(** [next_exact b fixed angle t max_days ~nutation]: the first exact hit after [t] of [b] at
    [fixed] ± [angle] within [max_days] days and the body's modelled span, or NaN. *)
val next_exact : Ephemeris.body -> float -> float -> float -> float -> nutation:bool -> float

(**/**)

val levels : float array -> float array * int array
val sweep : Ephemeris.body -> float array -> float -> float -> nutation:bool -> Search.events
val passes_at : int -> float array -> float array -> float array -> float -> float -> bool -> pass array
val house_ingresses_at : int -> float array -> float -> float -> bool -> float array array
val retrograde_periods_at : int -> float -> float -> bool -> period array
val next_exact_at : int -> float -> float -> float -> float -> bool -> float
val snapshot_at : float -> float -> float array -> float array -> float array -> float array array
