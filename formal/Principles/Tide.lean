import Principles.Residual
import Principles.Certificate
import Mathlib.Tactic.GCongr

/-! A remote source acts on two bodies at once. Keep both distances
    rather than replacing them by the smaller one. No separation of
    the line segment joining the two points from the source is needed. -/
noncomputable section
namespace Principles.Tide
open Finset Control

def slope (a b : ℝ) := 1/(a*b^2)+1/(a^2*b)
def limit (μ a b L : ℝ) := min (|μ|/a^2+|μ|/b^2) (|μ| * slope a b*L)

theorem magnitude (μ : ℝ) (p : Vec) (d : ℝ) (hd : 0 < d) (gap : d ≤ length p) :
    length (field μ p) ≤ |μ|/d^2 := by
  have hp := hd.trans_le gap
  have eq : field μ p = fun i => (-μ/length p^3)*p i := by
    funext i; unfold field; ring
  rw [eq,scaled,abs_div,abs_neg,abs_of_pos (pow_pos hp _)]
  rw [show |μ|/length p^3*length p = |μ|/length p^2 by field_simp]
  exact div_le_div_of_nonneg_left (abs_nonneg _) (by positivity) (pow_le_pow_left₀ hd.le gap 2)

private theorem strength (a b : ℝ) (pa : 0 < a) (pb : 0 < b) :
    1/(a^3*b^3) ≤ ((a+b)/(a^2*b^2))^2 := by
  field_simp
  nlinarith [mul_pos pa pb]

theorem difference (μ : ℝ) (p q : Vec) (hp : 0 < length p) (hq : 0 < length q) :
    length (field μ p-field μ q) ≤ |μ| * slope (length p) (length q)*length (p-q) := by
  let a := length p
  let b := length q
  let L := length (p-q)
  have pl : 0 ≤ L := Real.sqrt_nonneg _
  have ok : 0 ≤ L^2-(a-b)^2 := sub_nonneg.mpr (by
    simpa [a,b,L] using pow_le_pow_left₀ (abs_nonneg _) (reverse_triangle p q) 2)
  have coeff : slope a b = (a+b)/(a^2*b^2) := by
    have pa : 0 < a := hp
    have pb : 0 < b := hq
    unfold slope; field_simp
  have pos : 0 ≤ slope a b := by unfold slope a b; positivity
  change _ ≤ |μ| * slope a b*L
  rw [← sq_le_sq₀ (show 0 ≤ length _ from Real.sqrt_nonneg _) (by positivity),
    separation μ p q hp hq,mul_pow,mul_pow,sq_abs,coeff,mul_assoc]
  apply mul_le_mul_of_nonneg_left _ (sq_nonneg _)
  change ((a-b)*(a+b)/(a^2*b^2))^2 + (L^2-(a-b)^2)/(a^3*b^3) ≤ _
  rw [show ((a-b)*(a+b)/(a^2*b^2))^2 = (a-b)^2*((a+b)/(a^2*b^2))^2 by
    rw [mul_div_assoc,mul_pow]]
  rw [div_eq_mul_one_div (L^2-(a-b)^2)]
  linarith [mul_le_mul_of_nonneg_left (strength a b hp hq) ok]

theorem bound (μ : ℝ) (p q : Vec) {a b L : ℝ}
    (pa : 0 < a) (pb : 0 < b) (hp : a ≤ length p) (hq : b ≤ length q)
    (le : length (p-q) ≤ L) :
    length (field μ p-field μ q) ≤ limit μ a b L := by
  apply le_min
  · exact (triangle _ _).trans (add_le_add (magnitude μ p a pa hp) (magnitude μ q b pb hq))
  · apply (difference μ p q (pa.trans_le hp) (pb.trans_le hq)).trans
    have l : 0 ≤ length (p-q) := Real.sqrt_nonneg _
    have hl := l.trans le
    unfold slope
    gcongr
    exact pa.le.trans hp

end Principles.Tide


