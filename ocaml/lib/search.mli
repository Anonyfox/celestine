(** Certified event search on a function of time.

    Spec: [Spec.Search] (formal/Spec/Search.lean). Ephemeris-independent: every kernel takes the
    function of time as a closure [f t s] that writes its value and rate into [s], and is told its
    assumptions explicitly; those assumptions are the whole contract.

    Times are in whatever unit the closure uses (days for the ephemeris). Values are in degrees
    when [periodic] (reduced to \[0, 360) by the closure, lifted through 360° by the kernel), plain
    numbers otherwise; rates are value units per time unit.

    Guarantees, given the stated assumptions:
    - {!crossings} skips no crossing of any level, except two crossings of one level within one
      forced minimum step [tol] (a tangency), and reports each within [tol].
    - {!roots} and {!extrema} find each sign change once, with its direction, and none spurious,
      when sign changes are more than [step] apart.
    - Brackets are refined to width [2 tol] in at most [5 ⌈log₂(w₀ / 2tol)⌉] evaluations.

    Every reported time is within [tol] of the event of the closure taken as exact; a value error
    ε in the closure moves an event by ε/|rate|. *)

(** The closure's output: the value and its rate at the time asked for. *)
type sample = { mutable value : float; mutable rate : float }

(** Events in time order, as parallel arrays. *)
type events = {
  times : float array;
  directions : int array;  (** +1 upward / rate − → +; −1 downward / rate + → −. *)
  targets : int array;  (** index into [targets] for [crossings], −1 otherwise. *)
  values : float array;  (** the target, 0, or the value at the extremum. *)
  evaluations : int;  (** closure calls. *)
}

(** Raised on invalid arguments, with a message saying which. *)
exception Bad_input of string

(** [crossings ~f ~targets ~periodic ~t0 ~t1 ~curvature ~rate_error ~tol] is every time in
    \[[t0], [t1]\] at which the value of [f] meets one of [targets] (plus 360k when [periodic]),
    assuming |f″| ≤ [curvature] and |rate − f′| ≤ [rate_error] on the window
    ([Spec.Search.safe_step], [certify]). A value on a level counts as at-or-above it, so a start on
    a level moving up is an event at [t0]. Direction +1 is an upward crossing; [targets] in the
    result index the [targets] argument and [values] holds the level.

    @param targets sorted, distinct; in \[0, 360) when [periodic].
    @raise Bad_input unless [t0 <= t1] finite, [tol], [curvature] finite and > 0, [rate_error]
    finite and >= 0, and [targets] as above. *)
val crossings :
  f:(float -> sample -> unit) ->
  targets:float array ->
  periodic:bool ->
  t0:float ->
  t1:float ->
  curvature:float ->
  rate_error:float ->
  tol:float ->
  events

(** [roots ~f ~t0 ~t1 ~step ~tol] is every sign change of the value of [f] on \[[t0], [t1]\],
    sampled every [step], assuming zeros are more than [step] apart. Direction: the sign after the
    zero. [values] are 0, [targets] −1.

    @raise Bad_input unless [t0 <= t1] finite and [step], [tol] finite and > 0. *)
val roots : f:(float -> sample -> unit) -> t0:float -> t1:float -> step:float -> tol:float -> events

(** [extrema ~f ~periodic ~t0 ~t1 ~step ~tol] is every sign change of the rate of [f] (stations)
    on \[[t0], [t1]\], sampled every [step], assuming they are more than [step] apart. Direction +1
    is a minimum of the value (rate − → +), −1 a maximum ([Spec.Search.station_kind]). [values]
    holds the value at each extremum (reduced to \[0, 360) when [periodic]), [targets] −1.

    @raise Bad_input unless [t0 <= t1] finite and [step], [tol] finite and > 0. *)
val extrema :
  f:(float -> sample -> unit) -> periodic:bool -> t0:float -> t1:float -> step:float -> tol:float -> events
