import Celestine.Tangents

/-! Regularity of finite Kepler iterations and accuracy of derived rates.
Errors below are absolute. Rate units match the input time parameter. -/
noncomputable section
namespace Celestine.Analytic
open Curve
variable {t : ℝ}

theorem newton_regular (m e : Curve t) (hm : m.regular) (he : e.regular)
    (elliptic : |e.val| < 1) (n : ℕ) (x : Curve t) (hx : x.regular) :
    (newton m e n x).regular := by
  induction n generalizing x with
  | zero => exact hx
  | succ n ih =>
    have step : (keplerStep m e x).regular :=
      ⟨hx,⟨⟨hm,he,hx⟩,hx⟩,⟨trivial,he,hx⟩,(kepler_denom _ _ elliptic).ne'⟩
    rw [newton]
    split
    · exact step
    · exact ih _ step

/-- An approximate implicit derivative has two sources of error. The
    tangent residual includes arithmetic error. The angle uncertainty
    contributes via both sin E and cos E. -/
theorem eccentric_rate_error (e x y m de u v A B : ℝ)
    (elliptic : |e| < 1) (angleBound : |x-y| ≤ A)
    (residual : |u*(1-e*Real.cos x)-(m+de*Real.sin x)| ≤ B)
    (solution : v*(1-e*Real.cos y) = m+de*Real.sin y) :
    |u-v| ≤ (B+(|de|+|v*e|)*A)/(1-|e|) := by
  have lower : 1-|e| ≤ |1-e*Real.cos x| := by
    have h : |e*Real.cos x| ≤ |e| := by
      rw [abs_mul]
      simpa using mul_le_mul_of_nonneg_left (Real.abs_cos_le_one x) (abs_nonneg e)
    linarith [le_abs_self (e*Real.cos x),le_abs_self (1-e*Real.cos x)]
  rw [le_div_iff₀ (by linarith : 0 < 1-|e|)]
  apply (mul_le_mul_of_nonneg_left lower (abs_nonneg (u-v))).trans
  rw [← abs_mul, show (u-v)*(1-e*Real.cos x) =
    (u*(1-e*Real.cos x)-(m+de*Real.sin x))+
    (de*(Real.sin x-Real.sin y)+v*e*(Real.cos x-Real.cos y)) by linarith]
  apply (abs_add_le ..).trans
  apply add_le_add residual
  apply (abs_add_le ..).trans
  rw [abs_mul,abs_mul (v*e),add_mul]
  exact add_le_add
    (mul_le_mul_of_nonneg_left ((HarmonicSeries.sin_shift x y).trans angleBound) (abs_nonneg _))
    (mul_le_mul_of_nonneg_left ((HarmonicSeries.cos_shift x y).trans angleBound) (abs_nonneg _))

/-- A posteriori rate certificate. The exact cross product is d*v.
    The approximate residual includes the division's rounding error.
    Any positive lower bound on squared projected distance is usable. -/
theorem angular_error (v u d D c C lo E F G : ℝ) (positive : 0 < lo)
    (rangeBound : lo ≤ d) (cross : c = d*v) (den : |D-d| ≤ E)
    (num : |C-c| ≤ F) (last : |D*u-C| ≤ G) :
    |u-v| ≤ (G+F+E*|u|)/lo := by
  rw [le_div_iff₀ positive]
  apply (mul_le_mul_of_nonneg_left rangeBound (abs_nonneg (u-v))).trans
  rw [← abs_of_pos (positive.trans_le rangeBound),← abs_mul]
  rw [show (u-v)*d = (D*u-C+(C-c))-(D-d)*u by linarith]
  apply (abs_sub ..).trans
  rw [abs_mul]
  exact add_le_add ((abs_add_le ..).trans (add_le_add last num))
    (mul_le_mul_of_nonneg_right den (abs_nonneg _))

theorem certified_sign (u v E : ℝ) (error : |u-v| ≤ E) (away : E < |u|) :
    u < 0 ↔ v < 0 := by
  obtain ⟨h,k⟩ := abs_le.mp error
  rcases le_total u 0 with l|r
  · rw [abs_of_nonpos l] at away
    constructor <;> intro <;> linarith
  · rw [abs_of_nonneg r] at away
    constructor <;> intro <;> linarith

end Celestine.Analytic
