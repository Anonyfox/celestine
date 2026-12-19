(** Data layout of the derived ephemeris (internal): the types of the generated
    {!Ephemeris_data}, produced by [ocaml/gen/ephemeris_gen.ml] (Spec: [Spec.Ephemeris]).
    Polynomials in ascending powers of T, Julian centuries TDB from J2000; heliocentric, mean
    ecliptic and equinox of J2000. Use {!Ephemeris}. *)

(**/**)

(** One component (ρ, λ or β; Δψ or Δε): a polynomial in T plus its share of the series terms,
    in units of [q]. *)
type comp = { poly : float array; q : float }

(* Series terms shared by the components of a body (or of the nutation): Σ P_c(T) cos θ +
   P_s(T) sin θ per component, θ = Σ m_j · arg_j computed once for every component that uses it.
   [terms]: per distinct θ a header [count + Σ_c (order_c + 1) · 2^(4 + 3c)] (0 where component c
   has no term) followed by [count] entries [j·64 + (m_j + 32)] (nonzero multiples only).
   [coef]: per header, for each component present in order, the integers c₀ s₀ c₁ s₁ …, the
   coefficient of Tᵒ being [q_c · c_o / 10ᵒ] (so P(T) = q_c · Σ c_o (T/10)ᵒ). *)

(** A body: μ (AU³/day²), mean equinoctial elements a h k p q λ, argument polynomials (rad), the
    highest multiple used per argument, the components ρ (log radius ratio), λ (along-track),
    β (normal), and their shared terms. *)
type body = {
  mu : float;
  el : float array array;
  args : float array array;
  kmax : int array;
  comps : comp array;
  terms : int array;
  coef : int array;
}

(** A series of components alone (the nutation in longitude and obliquity): argument polynomials
    (rad), highest multiple per argument, components and their shared terms. *)
type nut = { n_args : float array array; n_kmax : int array; n_comps : comp array; n_terms : int array; n_coef : int array }

(** A planar vector series (x, y) whose components share one term list: the true lunar node (orbit
    normal's ecliptic components) and apogee (eccentricity vector). Terms as in [body] with one
    order per term (header [order + 8·count]); [cx], [cy]
    the integer coefficients of x and y per term, both in units of [q]. *)
type vec2 = {
  v_args : float array array;
  v_kmax : int array;
  v_px : float array;
  v_py : float array;
  v_q : float;
  v_terms : int array;
  v_cx : int array;
  v_cy : int array;
}
