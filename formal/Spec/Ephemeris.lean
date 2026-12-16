import Spec.Reals

/-!
# Apparent positions of the Sun, planets, Pluto and small bodies (module 5)

Physics: `Spec.Dynamics` (oracle). Derivation (`ocaml/gen/ephemeris_gen.ml`, stage D): every body's
heliocentric position in the mean ecliptic and equinox of J2000 is

  `P = |K| e^ρ (cos β (cos λ u + sin λ v) + sin β w)`,

with K the Kepler state of polynomial mean equinoctial elements (`Spec.Orbit`), (u, v, w) the
radial, along-track and normal unit vectors of K, and ρ, λ, β polynomials plus terms
`(A + A'T) cos θ + (B + B'T) sin θ`, θ an integer combination of mean longitudes. The runtime
rotates P into the frame of date with module 4's precession (`Spec.Frames`).

Which θ occur is first-order perturbation theory: a Gauss-rate term `c cos(θ + φ)` with θ
advancing at ν ≠ 0 integrates to `c sin(θ + φ)/ν` (`first_order_term`), and through
`δn = −(3/2)(n/a) δa` a semi-major-axis term enters λ as `−c cos(θ + φ)/ν²`
(`second_integral_term`). The amplitudes A, B are least squares against the oracle.

Runtime identities:
* `curvilinear_norm`: for orthonormal u, v, w the direction `curvilinear` is a unit vector, so ρ
  is exactly the log radius ratio and λ, β are angles;
* `longitude_rate`, `retrograde_iff`: the longitude rate is (x ẏ − y ẋ)/(x² + y²), so the
  retrograde flag is exactly the sign of x ẏ − y ẋ.
The second-order light-time step is certified numerically in the tests.
-/

namespace Spec.Ephemeris

open Reals Reals.V3

variable {R : Type} [Reals R]

/-- Orthonormal triple. -/
structure Frame (u v w : V3 R) : Prop where
  uu : dot u u = 1
  vv : dot v v = 1
  ww : dot w w = 1
  uv : dot u v = 0
  uw : dot u w = 0
  vw : dot v w = 0

/-- The direction `cos β (cos λ u + sin λ v) + sin β w`. -/
def curvilinear (u v w : V3 R) (l b : R) : V3 R :=
  add (add (smul (cos b * cos l) u) (smul (cos b * sin l) v)) (smul (sin b) w)

theorem curvilinear_norm {u v w : V3 R} (fr : Frame u v w) (l b : R) :
    dot (curvilinear u v w l b) (curvilinear u v w l b) = 1 := by
  have e : dot (curvilinear u v w l b) (curvilinear u v w l b) =
      (cos b * cos l) * (cos b * cos l) * dot u u + (cos b * sin l) * (cos b * sin l) * dot v v +
      sin b * sin b * dot w w + 2 * (cos b * cos l) * (cos b * sin l) * dot u v +
      2 * (cos b * cos l) * sin b * dot u w + 2 * (cos b * sin l) * sin b * dot v w := by
    simp only [curvilinear, dot, add, smul]; grind
  have := sin_sq_add_cos_sq l; have := sin_sq_add_cos_sq b
  rw [e, fr.uu, fr.vv, fr.ww, fr.uv, fr.uw, fr.vw]; grind

/-- Longitude rate on any local branch λ = arctan(y/x) (x ≠ 0): (x ẏ − y ẋ)/(x² + y²). -/
theorem longitude_rate {x y : R → R} {t xd yd : R} (hx : HasDeriv x xd t) (hy : HasDeriv y yd t)
    (h0 : x t ≠ 0) :
    HasDeriv (fun s => arctan (y s / x s)) ((x t * yd - y t * xd) / (x t * x t + y t * y t)) t := by
  have q := deriv_mul hy (deriv_inv hx h0)
  have h := deriv_comp (f := fun s => y s * (x s)⁻¹) (deriv_arctan (y t * (x t)⁻¹)) q
  have hx2 : 0 < x t * x t := by
    have := sq_nonneg' (x t); have : x t * x t ≠ 0 := fun h => h0 (mul_self_eq_zero h); grind
  have := sq_nonneg' (y t)
  have e : 1 / (1 + y t * (x t)⁻¹ * (y t * (x t)⁻¹)) * (yd * (x t)⁻¹ + y t * (-xd / (x t * x t))) =
      (x t * yd - y t * xd) / (x t * x t + y t * y t) := by
    have : x t * x t + y t * y t ≠ 0 := by grind
    grind
  rw [e] at h; exact deriv_congr (fun s => by grind) h

/-- Retrograde motion ⇔ negative cross product (the denominator is positive). -/
theorem retrograde_iff (x y xd yd : R) (h : x * x + y * y ≠ 0) :
    (x * yd - y * xd) / (x * x + y * y) < 0 ↔ x * yd - y * xd < 0 := by
  have := sq_nonneg' x; have := sq_nonneg' y
  have hp : 0 < x * x + y * y := by grind
  have i := inv_pos' hp
  constructor <;> intro hn
  · apply Classical.byContradiction; intro c
    have := mul_nonneg' (show 0 ≤ x * yd - y * xd by grind) (Std.le_of_lt i); grind
  · have := Lean.Grind.OrderedRing.mul_lt_mul_of_pos_right hn i; grind

private theorem phase_rate (ν φ t : R) : HasDeriv (fun s => ν * s + φ) ν t := by
  have := deriv_add (deriv_mul (deriv_const ν t) (deriv_id t)) (deriv_const φ t)
  rw [show 0 * t + ν * 1 + 0 = ν by grind] at this; exact this

/-- A first-order term: `c cos(ν t + φ)` integrates to `c sin(ν t + φ)/ν` (ν ≠ 0). -/
theorem first_order_term (c ν φ t : R) (hν : ν ≠ 0) :
    HasDeriv (fun s => c * sin (ν * s + φ) / ν) (c * cos (ν * t + φ)) t := by
  have := deriv_mul (deriv_const (c / ν) t) (deriv_comp (deriv_sin _) (phase_rate ν φ t))
  rw [show 0 * sin (ν * t + φ) + c / ν * (cos (ν * t + φ) * ν) = c * cos (ν * t + φ) by grind] at this
  exact deriv_congr (fun s => by grind) this

/-- The mean-longitude term: `−c cos(ν t + φ)/ν²` has derivative `c sin(ν t + φ)/ν`, whose
    derivative is `c cos(ν t + φ)` (`first_order_term`): the small divisor enters squared. -/
theorem second_integral_term (c ν φ t : R) (hν : ν ≠ 0) :
    HasDeriv (fun s => -(c * cos (ν * s + φ)) / (ν * ν)) (c * sin (ν * t + φ) / ν) t := by
  have := deriv_mul (deriv_const (-c / (ν * ν)) t) (deriv_comp (deriv_cos _) (phase_rate ν φ t))
  rw [show 0 * cos (ν * t + φ) + -c / (ν * ν) * (-sin (ν * t + φ) * ν) = c * sin (ν * t + φ) / ν
    by grind] at this
  exact deriv_congr (fun s => by grind) this

end Spec.Ephemeris
