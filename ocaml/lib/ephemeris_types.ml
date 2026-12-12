(* Data layout of the derived ephemeris (Spec.Ephemeris), produced by ocaml/gen/ephemeris_gen.ml.
   Polynomials: ascending powers of T (Julian centuries TDB from J2000). *)

(** One residual component (ρ, λ or β): a polynomial plus terms
    Σ P_c(T) cos θ + P_s(T) sin θ, θ = Σ mult_j · arg_j, coefficients c₀ s₀ c₁ s₁ … per term. *)
type comp = { poly : float array; order : int array; mult : int array; coef : float array }

(** A body: μ (AU³/day²), mean equinoctial elements a h k p q λ, argument polynomials (rad), the
    largest multiplier, and the components ρ (log radius ratio), λ (along-track), β (normal). *)
type body = { mu : float; el : float array array; args : float array array; kmax : int; comps : comp array }
