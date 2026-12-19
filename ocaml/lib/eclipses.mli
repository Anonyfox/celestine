(** Solar and lunar eclipses: greatest eclipse, type, gamma and magnitudes in the definitions of
    NASA's Five Millennium Canons; local circumstances of a solar eclipse; lunar contacts.

    Spec: [Spec.Eclipses] (formal/Spec/Eclipses.lean), on the positions of {!Ephemeris} and the
    root kernel of {!Search}. Geometry on geocentric (or topocentric) apparent Sun and Moon in the
    true equator and equinox of date, in Earth equatorial radii; inputs: the Canon's shadow
    conventions. Every time argument and result is a TT Julian Date. *)

(** A global eclipse at greatest eclipse. [e_jd] is the time of greatest eclipse (the minimum of
    the shadow axis distance). [e_central]: the shadow axis meets the Earth (solar only).
    [e_gamma]: the axis distance in Earth radii, signed north (+) or south. [e_magnitude]: the
    Canon magnitude (lunar: umbral, or penumbral for a penumbral eclipse). [e_umbral],
    [e_penumbral]: the lunar umbral and penumbral magnitudes, NaN for solar eclipses. *)
type eclipse = {
  e_solar : bool;
  e_jd : float;
  e_type : int;  (** solar: 0 total, 1 annular, 2 hybrid, 3 partial; lunar: 0 total, 1 partial, 2 penumbral *)
  e_central : bool;
  e_gamma : float;
  e_magnitude : float;
  e_umbral : float;
  e_penumbral : float;
}

(** [find t0 t1 ~solar ~lunar]: the eclipses of the selected kinds with greatest eclipse in
    \[[t0], [t1]\], in time order: for each new (solar) and full (lunar) moon, the minimum of the
    axis distance, then the Canon's test. *)
val find : float -> float -> solar:bool -> lunar:bool -> eclipse array

(** Local circumstances of a solar eclipse. [l_max]: time of maximum eclipse for the observer.
    [l_visible]: the Sun's centre is above the geometric horizon at some instant between the
    partial contacts. [l_magnitude]: fraction of the Sun's diameter covered at maximum;
    [l_obscuration]: fraction of its area. [l_contacts] are TT Julian Dates. *)
type solar_local = {
  l_type : int;  (** 0 none, 1 partial, 2 annular, 3 total *)
  l_visible : bool;
  l_max : float;
  l_magnitude : float;
  l_obscuration : float;
  l_contacts : float array;  (** partial begin, central begin, central end, partial end (NaN if none) *)
}

(** [solar_local ob t]: local circumstances for observer [ob] of the solar eclipse whose greatest
    eclipse is at [t] (as given by {!find}): the maximum is the deepest minimum of the topocentric
    Sun–Moon separation within ±0.4 day; contacts where the separation equals the sum (partial)
    or difference (central) of the apparent radii, one on each side of the maximum. With no
    eclipse at [ob], [l_type] is 0 and the contacts NaN. *)
val solar_local : Observe.observer -> float -> solar_local

(** [lunar_contacts t]: the contacts P1, U1, U2, U3, U4, P4 of the lunar eclipse whose greatest
    eclipse is at [t] (as given by {!find}), global, on the Canon magnitudes; NaN for phases that
    do not occur. *)
val lunar_contacts : float -> float array

(**/**)

val find_at : float -> float -> bool -> bool -> eclipse array
val solar_local_at : float -> float -> float -> float -> solar_local
val above_at : int -> float -> float -> float -> float -> float -> bool
val lunar_contacts_at : float -> float array
