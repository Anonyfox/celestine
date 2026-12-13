import Mathlib

/-!
# Apparent positions of the Sun, planets, Pluto and small bodies (module 5)

Physics: `Spec.Dynamics` (oracle). Derivation (`ocaml/gen/ephemeris_gen.ml`, stage D): every body's
heliocentric position in the mean ecliptic and equinox of J2000 is

  `P = |K| e^ρ (cos β (cos λ u + sin λ v) + sin β w)`,

with K the Kepler state of polynomial mean equinoctial elements (`Spec.Orbit`), (u, v, w) the
radial, along-track and normal unit vectors of K, and ρ, λ, β polynomials plus terms
`(A + A'T) cos θ + (B + B'T) sin θ`, θ an integer combination of mean longitudes. The runtime
rotates P into the frame of date with module 4's precession (`Spec.Frames`).

Which θ occur is physics: first-order perturbation theory. With the Gauss rates of the elements
of body i perturbed by body k expanded over the two mean longitudes,
`Ė = Σ c_pq cos(θ_pq + φ_pq)`, θ_pq = p λ_i + q λ_k advancing at ν = p n_i + q n_k ≠ 0, each term
integrates to `δE = c sin(θ + φ)/ν` (`first_order_term`), and the mean-motion change
`δn = −(3/2)(n/a) δa` integrates once more into the mean longitude, `−c cos(θ + φ)/ν²`
(`second_integral_term`), the small divisor squared. In the orbit frame each element term
appears at θ, θ ± λ_i, θ ± 2λ_i. The amplitudes A, B are least squares against the oracle (all
orders of the theory); lines left in the residual are added as low-order integer combinations.
Truncation is by a stated tolerance per body.

This file proves the runtime identities:
* `curvilinear_norm`: the reconstruction has length |K| e^ρ for orthonormal u, v, w, so ρ is
  exactly the log radius ratio and λ, β are angles (no quadratic cross terms);
* `longitude_rate`, `retrograde_iff`: the longitude rate is (x ẏ − y ẋ)/(x² + y²), so the
  retrograde flag is exactly the sign of the cross product x ẏ − y ẋ: no angle unwrapping, no
  finite differences;
* the second-order light-time step P(t − τ) ≈ P − τ Ṗ + τ² P̈/2 (P̈ from the Kepler acceleration)
  is certified numerically against exact evaluation at t − τ over the whole span (tests), not
  proven here.
-/

namespace Spec.Ephemeris

open Real

variable {V : Type*} [NormedAddCommGroup V] [InnerProductSpace ℝ V]

/-- Orthonormal triple. -/
structure Frame (u v w : V) : Prop where
  nu : ‖u‖ = 1
  nv : ‖v‖ = 1
  nw : ‖w‖ = 1
  uv : inner ℝ u v = 0
  uw : inner ℝ u w = 0
  vw : inner ℝ v w = 0

theorem curvilinear_norm {u v w : V} (fr : Frame u v w) (l b : ℝ) :
    ‖(cos b * cos l) • u + (cos b * sin l) • v + sin b • w‖ = 1 := by
  have h2 : ‖(cos b * cos l) • u + (cos b * sin l) • v + sin b • w‖ ^ 2 = 1 := by
    rw [← real_inner_self_eq_norm_sq]
    simp only [inner_add_left, inner_add_right, inner_smul_left, inner_smul_right,
      real_inner_self_eq_norm_sq, fr.nu, fr.nv, fr.nw, fr.uv, fr.uw, fr.vw, real_inner_comm u v,
      real_inner_comm u w, real_inner_comm v w, RCLike.conj_to_real]
    nlinarith [sin_sq_add_cos_sq b, sin_sq_add_cos_sq l]
  have hn := norm_nonneg ((cos b * cos l) • u + (cos b * sin l) • v + sin b • w)
  nlinarith [sq_nonneg (‖(cos b * cos l) • u + (cos b * sin l) • v + sin b • w‖ - 1)]

/-- Longitude rate on any local branch λ = arctan(y/x) (x ≠ 0): (x ẏ − y ẋ)/(x² + y²). -/
theorem longitude_rate (x y : ℝ → ℝ) (t xd yd : ℝ) (hx : HasDerivAt x xd t) (hy : HasDerivAt y yd t)
    (h0 : x t ≠ 0) :
    HasDerivAt (fun s => arctan (y s / x s)) ((x t * yd - y t * xd) / (x t ^ 2 + y t ^ 2)) t := by
  have hq := hy.div hx h0
  have := hq.arctan
  convert this using 1
  simp only [Pi.div_apply]
  have hx2 : 0 < x t ^ 2 := by positivity
  field_simp

/-- Retrograde motion ⇔ negative cross product (the denominator is positive). -/
theorem retrograde_iff (x y xd yd : ℝ) (h : x ^ 2 + y ^ 2 ≠ 0) :
    (x * yd - y * xd) / (x ^ 2 + y ^ 2) < 0 ↔ x * yd - y * xd < 0 := by
  have hp : 0 < x ^ 2 + y ^ 2 := lt_of_le_of_ne (by positivity) (Ne.symm h)
  exact div_neg_iff.trans ⟨fun h' => h'.elim (fun a => absurd a.2 (not_lt.mpr hp.le)) (fun a => a.1),
    fun h' => Or.inr ⟨h', hp⟩⟩

/-- A first-order term: `c cos(ν t + φ)` integrates to `c sin(ν t + φ)/ν` (ν ≠ 0). -/
theorem first_order_term (c ν φ t : ℝ) (hν : ν ≠ 0) :
    HasDerivAt (fun s => c * sin (ν * s + φ) / ν) (c * cos (ν * t + φ)) t := by
  have h := ((hasDerivAt_id t).const_mul ν |>.add_const φ).sin
  have h2 := (h.const_mul c).div_const ν
  convert h2 using 1
  simp only [id]
  field_simp

/-- The mean-longitude term: `−c cos(ν t + φ)/ν²` has second derivative `c cos(ν t + φ)`, so a
    semi-major-axis term `c cos(ν t + φ)` (through δn = −(3/2)(n/a) δa) enters λ with ν² below. -/
theorem second_integral_term (c ν φ t : ℝ) (hν : ν ≠ 0) :
    HasDerivAt (fun s => c * sin (ν * s + φ) / ν) (c * cos (ν * t + φ)) t ∧
    HasDerivAt (fun s => -(c * cos (ν * s + φ)) / ν ^ 2) (c * sin (ν * t + φ) / ν) t := by
  refine ⟨first_order_term c ν φ t hν, ?_⟩
  have h := ((hasDerivAt_id t).const_mul ν |>.add_const φ).cos
  have h2 := ((h.const_mul c).neg).div_const (ν ^ 2)
  convert h2 using 1
  simp only [id]
  field_simp

end Spec.Ephemeris
