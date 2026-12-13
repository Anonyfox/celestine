(* Data layout of the derived ephemeris (Spec.Ephemeris), produced by ocaml/gen/ephemeris_gen.ml.
   Polynomials: ascending powers of T (Julian centuries TDB from J2000). *)

(** One residual component (ρ, λ or β): a polynomial plus terms Σ P_c(T) cos θ + P_s(T) sin θ,
    θ = Σ m_j · arg_j. [terms]: per term a header [order + 8·count] followed by [count] entries
    [j·64 + (m_j + 32)] (nonzero multiples only). [coef]: per term the integers c₀ s₀ c₁ s₁ …, the
    coefficient of Tᵒ being [q · c_o / 10ᵒ] (so P(T) = q · Σ c_o (T/10)ᵒ). *)
type comp = { poly : float array; q : float; terms : int array; coef : int array }

(** A body: μ (AU³/day²), mean equinoctial elements a h k p q λ, argument polynomials (rad), the
    highest multiple used per argument, and the components ρ (log radius ratio), λ (along-track),
    β (normal). *)
type body = { mu : float; el : float array array; args : float array array; kmax : int array; comps : comp array }

(** A series of components alone (the nutation in longitude): argument polynomials (rad), highest
    multiple per argument, components. *)
type nut = { n_args : float array array; n_kmax : int array; n_comps : comp array }

(** A planar vector series (x, y) whose components share one term list: the true lunar node (orbit
    normal's ecliptic components) and apogee (eccentricity vector). Terms as in [comp]; [cx], [cy]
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
