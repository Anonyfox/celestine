import Spec.Reals

/-!
# Fast sine and cosine (shared kernel, used from module 4 on)

Runtime: reduce `x = k·π/2 + r` (Cody–Waite, two-part π/2), `|r| ≤ π/4 < 1`, then the Taylor
polynomials `sinPoly`, `cosPoly` and the quadrant identities (`quadrant`). The polynomial errors
are at most `|r|¹³/13! < 1.7e-10·|r|¹³` and `|r|¹⁴/14!` (`sinPoly_bound`, `cosPoly_bound`); for
`|r| ≤ π/4` that is below 7e-12. Reduction rounding is measured in the tests.
-/

namespace Spec.Numerics.FastTrig

open Reals

variable {R : Type} [Reals R]

/-- Odd Taylor polynomial of sine through r¹¹. -/
def sinPoly (r : R) : R :=
  r - r^3/6 + r^5/120 - r^7/5040 + r^9/362880 - r^11/39916800

/-- Even Taylor polynomial of cosine through r¹². -/
def cosPoly (r : R) : R :=
  1 - r^2/2 + r^4/24 - r^6/720 + r^8/40320 - r^10/3628800 + r^12/479001600

theorem sinPoly_bound (r : R) : abs (sin r - sinPoly r) ≤ abs r ^ 13 / 6227020800 := by
  have h := sin_taylor 6 r
  have e1 : taylor r 6 true = sinPoly r := by simp [taylor, fact, sinPoly]; grind
  have e2 : (fact (2 * 6 + 1) : R) = 6227020800 := by simp [fact]; grind
  rwa [e1, e2] at h

theorem cosPoly_bound (r : R) : abs (cos r - cosPoly r) ≤ abs r ^ 14 / 87178291200 := by
  have h := cos_taylor 7 r
  have e1 : taylor r 7 false = cosPoly r := by simp [taylor, fact, cosPoly]; grind
  have e2 : (fact (2 * 7) : R) = 87178291200 := by simp [fact]; grind
  rwa [e1, e2] at h

/-- Quadrant identities after reduction by `π/2`. -/
theorem quadrant (r : R) :
    sin (r + pi / 2) = cos r ∧ sin (r + pi) = -sin r ∧
      sin (r + 3 * pi / 2) = -cos r ∧ sin (r + 2 * pi) = sin r := by
  refine ⟨sin_add_pi_div_two r, sin_add_pi r, ?_, ?_⟩
  · rw [show r + 3 * pi / 2 = (r + pi) + pi / 2 by grind, sin_add_pi_div_two, cos_add_pi]
  · rw [show r + 2 * pi = (r + pi) + pi by grind, sin_add_pi, sin_add_pi]; grind

end Spec.Numerics.FastTrig
