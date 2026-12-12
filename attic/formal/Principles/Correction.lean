import Principles.Cubic

/-! Noisy Halley step. Allow errors in both coordinates, including
    their effect on the denominator and the clock residual. -/
noncomputable section
namespace Principles.Ellipse

private theorem product {a b x y ε : ℝ} (ax : |a-x| ≤ ε) (by' : |b-y| ≤ ε) :
    |a*b-x*y| ≤ (|a|+|y|)*ε := by
  rw [show a*b-x*y = a*(b-y)+(a-x)*y by ring]
  apply (abs_add_le ..).trans
  rw [abs_mul,abs_mul,add_mul,mul_comm |y|]
  exact add_le_add (mul_le_mul_of_nonneg_left by' (abs_nonneg _))
    (mul_le_mul_of_nonneg_right ax (abs_nonneg _))

private theorem noise {D A z d r a w ε : ℝ} (ep : 0 ≤ ε) (small : ε ≤ 1/1000)
    (lo : 1/2 ≤ D) (hi : D ≤ 3/2) (aa : |A| ≤ 1/2) (zz : |z| ≤ 1/25)
    (near : |d| ≤ 23/1000) (dr : |r-D| ≤ ε) (da : |a-A| ≤ ε) (dw : |w-z| ≤ ε) :
    D^2-3/200 ≤ den r a w ∧
    |w*r-den r a w*d-(z*D-den D A z*d)| ≤ 17/10*ε := by
  have rr : |r| ≤ 1501/1000 := by
    have := abs_add_le (r-D) D
    rw [sub_add_cancel,abs_of_pos (by linarith : 0 < D)] at this; linarith
  have ap : |a| ≤ 501/1000 := by
    have := abs_add_le (a-A) A
    rw [sub_add_cancel] at this; linarith
  have dp : |D| ≤ 3/2 := by rw [abs_of_pos (by linarith : 0 < D)]; exact hi
  have dd : |den r a w-den D A z| ≤ 4*ε := by
    rw [show den r a w-den D A z = r*r-D*D+(a*w-A*z)/2 by unfold den; ring]
    apply (abs_add_le ..).trans
    rw [abs_div,abs_of_pos (by norm_num : (0:ℝ) < 2)]
    linarith [product dr dr,product da dw,mul_le_mul_of_nonneg_right rr ep,
      mul_le_mul_of_nonneg_right dp ep,mul_le_mul_of_nonneg_right ap ep,
      mul_le_mul_of_nonneg_right zz ep]
  constructor
  · have az := mul_le_mul aa zz (abs_nonneg _) (by norm_num)
    rw [← abs_mul] at az
    have le := (abs_le.mp dd).1
    unfold den at le ⊢
    linarith [(abs_le.mp az).1]
  · rw [show w*r-den r a w*d-(z*D-den D A z*d) = r*w-D*z-(den r a w-den D A z)*d by ring]
    apply (abs_sub ..).trans
    rw [abs_mul]
    linarith [product dr dw,mul_le_mul_of_nonneg_right rr ep,mul_le_mul_of_nonneg_right zz ep,
      mul_le_mul dd near (abs_nonneg _) (by positivity)]

theorem correction (o : Ellipse) (m u r a ε : ℝ) (ecc : o.e ≤ 1/2)
    (small : ε ≤ 1/1000) (near : |u-o.phase m| ≤ 23/1000)
    (dr : |r-o.radius u| ≤ ε) (da : |a-o.radial u| ≤ ε) :
    let w := a-(u-(m-o.y))
    0 < den r a w ∧
    |u+step r a w-o.phase m| ≤ 11/50*|u-o.phase m|^3+8*ε := by
  intro w
  let D := o.radius u
  let A := o.radial u
  let z := m-o.clock u
  let d := o.phase m-u
  have ep := (abs_nonneg _).trans dr
  have lo : 1/2 ≤ D := by unfold D; linarith [o.lower u]
  have hi : D ≤ 3/2 := by unfold D; linarith [o.upper u]
  have aa : |A| ≤ 1/2 := (o.radial_bound u).trans ecc
  have dw : |w-z| ≤ ε := by
    rw [show w-z = a-o.radial u by unfold w z; rw [o.clock_form]; ring]
    exact da
  rw [abs_sub_comm u (o.phase m)] at near ⊢
  have zz : |z| ≤ 1/25 := by
    have rem := o.remainder u (o.phase m)
    rw [o.solution] at rem
    change |z-D*d| ≤ o.e/2*d^2 at rem
    have t := abs_add_le (z-D*d) (D*d)
    rw [sub_add_cancel,abs_mul,abs_of_pos (by linarith : 0 < D)] at t
    have dd := pow_le_pow_left₀ (abs_nonneg _) near 2
    rw [sq_abs] at dd
    change |d| ≤ _ at near
    change d^2 ≤ _ at dd
    linarith [mul_le_mul hi near (abs_nonneg _) (by norm_num),
      mul_le_mul_of_nonneg_right ecc (sq_nonneg d)]
  change |d| ≤ _ at near
  have err := noise ep small lo hi aa zz near dr da dw
  have safe : 11/50 ≤ den r a w := by nlinarith [err.1]
  have dp : 0 < den r a w := by linarith
  have coef : |D-A*d/2| * (o.e/6)+A^2/4 ≤ (11/50)*den r a w := by
    have ad := mul_le_mul aa near (abs_nonneg _) (by norm_num)
    rw [← abs_mul] at ad
    have rad : |D-A*d/2| ≤ D+23/4000 := abs_le.mpr
      ⟨by linarith [(abs_le.mp ad).2],by linarith [(abs_le.mp ad).1]⟩
    have circle : (1-D)^2+A^2 ≤ 1/4 := by
      unfold D A; rw [o.norm_identity]; nlinarith [o.nonneg]
    linarith [err.1,mul_le_mul rad ecc o.nonneg (by linarith),sq_nonneg (282*D-175)]
  have rem := o.third_order u (o.phase m)
  rw [o.solution] at rem
  have num : |z*D-den D A z*d| ≤ (11/50)*den r a w*|d|^3 :=
    (numerator rem).trans (mul_le_mul_of_nonneg_right coef (by positivity))
  refine ⟨dp,?_⟩
  rw [show u+step r a w-o.phase m = step r a w-d by unfold d; ring,
    step,div_sub' dp.ne',abs_div,abs_of_pos dp,div_le_iff₀ dp]
  have tr := abs_add_le (w*r-den r a w*d-(z*D-den D A z*d)) (z*D-den D A z*d)
  rw [sub_add_cancel] at tr
  change _ ≤ (11/50*|d|^3+8*ε)*_
  linarith [err.2,mul_le_mul_of_nonneg_left safe ep]

end Principles.Ellipse

