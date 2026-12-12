import Mathlib

/-!
# Fast sine and cosine (shared kernel, used from module 4 on)

Runtime: reduce `x = k·π/2 + r` (Cody–Waite, two-part π/2), `|r| ≤ π/4 < 1`, then the Taylor
polynomials `sinPoly`, `cosPoly` and the quadrant identities (`quadrant`). The polynomial error is
below `|r|¹³·14/(13!·13) < 2.2e-11` for `|r| ≤ π/4` (`sinPoly_bound`, `cosPoly_bound`, from mathlib's
`Complex.exp_bound` applied to `exp(i r)`). Reduction rounding is measured in the tests.
-/

namespace Spec.Numerics.FastTrig

open Real Complex

/-- Odd Taylor polynomial of sine through r¹¹. -/
noncomputable def sinPoly (r : ℝ) : ℝ :=
  r - r^3/6 + r^5/120 - r^7/5040 + r^9/362880 - r^11/39916800

/-- Even Taylor polynomial of cosine through r¹². -/
noncomputable def cosPoly (r : ℝ) : ℝ :=
  1 - r^2/2 + r^4/24 - r^6/720 + r^8/40320 - r^10/3628800 + r^12/479001600

theorem partial_sum (r : ℝ) :
    (∑ m ∈ Finset.range 13, ((r : ℂ) * I) ^ m / (m.factorial : ℂ)) =
      ((cosPoly r : ℝ) : ℂ) + ((sinPoly r : ℝ) : ℂ) * I := by
  simp only [Finset.sum_range_succ, Finset.sum_range_zero, Nat.factorial, sinPoly, cosPoly]
  push_cast
  ring_nf
  simp only [I_sq, I_pow_four, show I ^ 3 = -I by rw [pow_succ, I_sq]; ring]
  have h5 : I ^ 5 = I := by rw [show (5:ℕ) = 4 + 1 by rfl, pow_succ, I_pow_four, one_mul]
  have h6 : I ^ 6 = -1 := by rw [show (6:ℕ) = 4 + 2 by rfl, pow_add, I_pow_four, I_sq]; ring
  have h7 : I ^ 7 = -I := by rw [show (7:ℕ) = 4 + 3 by rfl, pow_add, I_pow_four, pow_succ, I_sq]; ring
  have h8 : I ^ 8 = 1 := by rw [show (8:ℕ) = 4 * 2 by rfl, pow_mul, I_pow_four]; ring
  have h9 : I ^ 9 = I := by rw [show (9:ℕ) = 8 + 1 by rfl, pow_succ, h8, one_mul]
  have h10 : I ^ 10 = -1 := by rw [show (10:ℕ) = 8 + 2 by rfl, pow_add, h8, I_sq]; ring
  have h11 : I ^ 11 = -I := by rw [show (11:ℕ) = 8 + 3 by rfl, pow_add, h8, pow_succ, I_sq]; ring
  have h12 : I ^ 12 = 1 := by rw [show (12:ℕ) = 4 * 3 by rfl, pow_mul, I_pow_four]; ring
  simp only [h5, h6, h7, h8, h9, h10, h11, h12]
  ring

theorem sinPoly_bound (r : ℝ) (hr : |r| ≤ 1) :
    |Real.sin r - sinPoly r| ≤ |r| ^ 13 * (14 / (6227020800 * 13)) := by
  have hx : ‖(r : ℂ) * I‖ ≤ 1 := by simpa [norm_mul, Complex.norm_I] using hr
  have h := Complex.exp_bound hx (n := 13) (by norm_num)
  rw [partial_sum] at h
  have him : (Complex.exp ((r : ℂ) * I) - (((cosPoly r : ℝ) : ℂ) + ((sinPoly r : ℝ) : ℂ) * I)).im
      = Real.sin r - sinPoly r := by
    simp [Complex.exp_ofReal_mul_I_im, Complex.sub_im, Complex.add_im, Complex.mul_im]
  rw [← him]
  refine (Complex.abs_im_le_norm _).trans (h.trans (le_of_eq ?_))
  simp [Complex.norm_I, Nat.factorial]
  norm_num

theorem cosPoly_bound (r : ℝ) (hr : |r| ≤ 1) :
    |Real.cos r - cosPoly r| ≤ |r| ^ 13 * (14 / (6227020800 * 13)) := by
  have hx : ‖(r : ℂ) * I‖ ≤ 1 := by simpa [norm_mul, Complex.norm_I] using hr
  have h := Complex.exp_bound hx (n := 13) (by norm_num)
  rw [partial_sum] at h
  have hre : (Complex.exp ((r : ℂ) * I) - (((cosPoly r : ℝ) : ℂ) + ((sinPoly r : ℝ) : ℂ) * I)).re
      = Real.cos r - cosPoly r := by
    simp [Complex.exp_ofReal_mul_I_re, Complex.sub_re, Complex.add_re, Complex.mul_re]
  rw [← hre]
  refine (Complex.abs_re_le_norm _).trans (h.trans (le_of_eq ?_))
  simp [Complex.norm_I, Nat.factorial]
  norm_num

/-- Quadrant identities after reduction by `π/2`. -/
theorem quadrant (r : ℝ) :
    Real.sin (r + π / 2) = Real.cos r ∧ Real.sin (r + π) = -Real.sin r ∧
      Real.sin (r + 3 * π / 2) = -Real.cos r ∧ Real.sin (r + 2 * π) = Real.sin r := by
  refine ⟨Real.sin_add_pi_div_two r, Real.sin_add_pi r, ?_, Real.sin_add_two_pi r⟩
  rw [show r + 3 * π / 2 = (r + π) + π / 2 by ring, Real.sin_add_pi_div_two, Real.cos_add_pi]

end Spec.Numerics.FastTrig
