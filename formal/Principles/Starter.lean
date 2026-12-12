import Principles.Quadrant

/-! The first step has residual A and a positive sum-of-squares
    denominator. Factor its perturbation as a determinant. -/
noncomputable section
namespace Principles.Ellipse
open Rotor

theorem initial_sensitivity {r a D A ε : ℝ} (low : 1/2 ≤ D) (high : D ≤ 3/2)
    (bound : |A| ≤ 1/2) (small : ε ≤ 1/1000) (dr : |r-D| ≤ ε) (da : |a-A| ≤ ε) :
    0 < den r a a ∧ |step r a a-step D A A| ≤ 16*ε := by
  have ep := (abs_nonneg _).trans dr
  have rp : 49/100 ≤ r := by linarith [(abs_le.mp dr).1]
  have dp : 0 < D := by linarith
  have prod : 49/200 ≤ r*D := by linarith [mul_le_mul rp low (by norm_num) (by linarith)]
  have first : |a*D-A*r| ≤ 2*ε := by
    rw [show a*D-A*r=(a-A)*D-A*(r-D) by ring]
    apply (abs_sub ..).trans
    rw [abs_mul,abs_mul,abs_of_pos dp]
    linarith [mul_le_mul da high dp.le ep,mul_le_mul bound dr (abs_nonneg _) (by norm_num)]
  have near : |a| ≤ 501/1000 := by
    have le := abs_add_le (a-A) A
    rw [sub_add_cancel] at le; linarith
  have second : |r*D-a*A/2| ≤ 16/10*(r*D) := by
    have le := mul_le_mul near bound (abs_nonneg _) (by norm_num)
    rw [← abs_mul] at le
    exact abs_le.mpr ⟨by linarith [(abs_le.mp le).2],by linarith [(abs_le.mp le).1]⟩
  have rpos : 0 < den r a a := by unfold den; nlinarith
  have dpos : 0 < den D A A := by unfold den; nlinarith
  have bot : 1/5*(r*D) ≤ den r a a*den D A A := by
    have l : r^2 ≤ den r a a := by unfold den; nlinarith
    have b : D^2 ≤ den D A A := by unfold den; nlinarith
    linarith [mul_le_mul l b (sq_nonneg _) rpos.le,
      mul_le_mul_of_nonneg_right prod (show 0 ≤ r*D by linarith)]
  refine ⟨rpos,?_⟩
  rw [step,step,div_sub_div _ _ rpos.ne' dpos.ne',abs_div,abs_of_pos (mul_pos rpos dpos),
    div_le_iff₀ (mul_pos rpos dpos)]
  rw [show a*r*den D A A-den r a a*(A*D) = (a*D-A*r)*(r*D-a*A/2) by unfold den; ring,
    abs_mul]
  linarith [mul_le_mul first second (abs_nonneg _) (by positivity),
    mul_le_mul_of_nonneg_left bot ep]

def seed (o : Ellipse) (m : ℝ) : Wheel := ⟨0,reduce (m-o.y)⟩

theorem begin_solve (o : Ellipse) (m : ℝ) (ecc : o.e ≤ 1/2) (n : ℕ) (hn : 0 < n)
    (J F : ℝ) (room : o.e+J ≤ 1)
    (near : |o.halley m (m-o.y)-o.phase m|+16/10^20 ≤ J)
    (err : 1/10^20+(1+1/10^20)*trunc n (o.e+J) ≤ F) :
    o.Close m (o.advance n (o.seed m)) J F := by
  have old : o.Close m (o.seed m) o.e (1/10^20) := by
    constructor
    · simpa only [angle,seed,add_zero] using o.starter m
    · simpa only [angle,seed,add_zero] using accurate (m-o.y)
  apply o.move old n hn J F room _ err
  let u := m-o.y
  let D := o.radius u
  let A := o.radial u
  have a : o.e*(1/10^20) ≤ 1/10^20 := by linarith
  obtain ⟨dr,da⟩ := components o (accurate u)
  have d := (initial_sensitivity (by linarith [o.lower u] : 1/2 ≤ o.radius u)
    (by linarith [o.upper u]) ((o.radial_bound u).trans ecc)
    (by norm_num) (dr.trans a) (da.trans a)).2
  have eq : o.halley m u = u+step D A A := by
    unfold halley
    rw [show m-o.clock u = A by rw [o.clock_form]; unfold u A; ring]
    rfl
  apply (abs_sub_le _ (o.halley m u) _).trans
  apply le_trans _ near
  rw [add_comm]
  apply add_le_add_left
  rw [eq]
  unfold u D A
  simp only [angle,seed,delta,add_zero,sub_zero,add_sub_add_left_eq_sub]
  exact d.trans (by norm_num)

end Principles.Ellipse

