import Principles.FastClock
import Principles.Remainder

/-! A sharper expansion at the current phase. Keep the covariance of
    radius and radial momentum and the sign of the starter correction.
    This removes the preliminary Newton step through e = 1/2. -/
noncomputable section
namespace Principles.Ellipse
open Set Real

variable (o : Ellipse)
theorem rate_radial (u : ℝ) : HasDerivAt o.radial (1-o.radius u) u := by
  convert ((hasDerivAt_sin u).const_mul (1-o.x)).add
    ((hasDerivAt_cos u).const_mul o.y) using 1
  unfold radius; ring

theorem third_order (u v : ℝ) :
    |o.clock v-o.clock u-o.radius u*(v-u)-o.radial u/2*(v-u)^2| ≤ o.e/6*|v-u|^3 := by
  by_cases same : u = v
  · simp [same]
  let F := fun t => o.clock t+o.radius t*(v-t)+o.radial t/2*(v-t)^2
  let G := fun t => (v-t)^3
  have df : ∀ t ∈ uIcc u v, HasDerivAt F ((1-o.radius t)/2*(v-t)^2) t := by
    intro t _
    have d := (hasDerivAt_id' t).const_sub v
    convert ((o.clock_rate t).add ((o.radius_rate t).mul d)).add
      (((o.rate_radial t).div_const 2).mul (d.pow 2)) using 1
    norm_num; ring
  have dg : ∀ t ∈ uIcc u v, HasDerivAt G (-3*(v-t)^2) t := by
    intro t _
    convert ((hasDerivAt_id' t).const_sub v).pow 3 using 1
    norm_num
  obtain ⟨t,_,ne,e⟩ := Taylor.witness same df dg
  unfold F G at e
  have eq : o.clock v-o.clock u-o.radius u*(v-u)-o.radial u/2*(v-u)^2 =
      (1-o.radius t)/6*(v-u)^3 := by
    apply mul_right_cancel₀ (pow_ne_zero 2 (sub_ne_zero.mpr ne.symm))
    linear_combination e/3
  rw [eq,abs_mul,abs_pow,abs_div,abs_of_pos (by norm_num : (0:ℝ)<6)]
  have l : |1-o.radius t| ≤ o.e := abs_le.mpr ⟨by linarith [o.upper t],by linarith [o.lower t]⟩
  exact mul_le_mul_of_nonneg_right (div_le_div_of_nonneg_right l (by norm_num)) (by positivity)

def den (D A z : ℝ) := D^2+A*z/2
def step (D A z : ℝ) := z*D/den D A z

theorem numerator {D A z d e : ℝ}
    (rem : |z-D*d-A/2*d^2| ≤ e/6*|d|^3) :
    |z*D-den D A z*d| ≤ (|D-A*d/2| * (e/6)+A^2/4)*|d|^3 := by
  rw [show z*D-den D A z*d = (D-A*d/2)*(z-D*d-A/2*d^2)-A^2/4*d^3 by unfold den; ring]
  apply (abs_sub ..).trans
  rw [abs_mul,abs_mul,abs_of_nonneg (by positivity : 0 ≤ A^2/4),abs_pow]
  linarith [mul_le_mul_of_nonneg_left rem (abs_nonneg (D-A*d/2))]

theorem first_with (m : ℝ) (ecc : o.e ≤ 1/2) (K : ℝ) (kp : 0 ≤ K)
    (test : ∀ D A : ℝ, 1-o.e ≤ D → (1-D)^2+A^2 = o.e^2 →
      D*(o.e/6)+A^2/4 ≤ K*den D A A) :
    |o.halley m (m-o.y)-o.phase m| ≤ K*o.e^3 := by
  let u := m-o.y
  let d := o.phase m-u
  let D := o.radius u
  let A := o.radial u
  have diff : m-o.clock u = A := by rw [o.clock_form]; unfold u A; ring
  have aligned : 0 ≤ A*d := by
    rw [← diff]
    rcases le_total u (o.phase m) with l|l
    · exact mul_nonneg (sub_nonneg.mpr (by simpa [o.solution] using o.monotone.monotone l))
        (sub_nonneg.mpr l)
    · exact mul_nonneg_of_nonpos_of_nonpos
        (sub_nonpos.mpr (by simpa [o.solution] using o.monotone.monotone l))
        (sub_nonpos.mpr l)
  have small : |d| ≤ o.e := by rw [show d=o.phase m-u by rfl,abs_sub_comm]; exact o.starter m
  have hd : 1/2 ≤ D := by unfold D; linarith [o.lower u]
  have aa : |A| ≤ o.e := o.radial_bound _
  have ok : 0 < den D A A := by unfold den; nlinarith
  have room : |D-A*d/2| ≤ D := by
    have le := mul_le_mul (aa.trans ecc) (small.trans ecc) (abs_nonneg _) (by norm_num)
    rw [← abs_mul] at le
    exact abs_le.mpr ⟨by linarith [le_abs_self (A*d)],by linarith⟩
  have coeff : |D-A*d/2| * (o.e/6)+A^2/4 ≤ K*den D A A :=
    (add_le_add_right (mul_le_mul_of_nonneg_right room (div_nonneg o.nonneg
      (by norm_num : (0:ℝ) ≤ 6))) _).trans (test D A (o.lower u) (o.norm_identity u))
  have r := o.third_order u (o.phase m)
  rw [o.solution,diff] at r
  change |u+step D A (m-o.clock u)-o.phase m| ≤ _
  rw [diff,show u+step D A A-o.phase m = step D A A-d by unfold d; ring,
    step,div_sub' ok.ne',abs_div,abs_of_pos ok,div_le_iff₀ ok]
  apply (numerator r).trans
  exact (mul_le_mul coeff (pow_le_pow_left₀ (abs_nonneg _) small 3)
    (by positivity) (by positivity)).trans (by apply le_of_eq; ring)

theorem first (m : ℝ) (ecc : o.e ≤ 1/2) :
    |o.halley m (m-o.y)-o.phase m| ≤ 9/50*o.e^3 := by
  apply o.first_with m ecc _ (by norm_num)
  intro D A low circle
  unfold den
  have le := mul_le_mul_of_nonneg_left ecc (by linarith : 0 ≤ D)
  linarith [sq_nonneg (204*D-121),pow_le_pow_left₀ o.nonneg ecc 2]

theorem first_small (m : ℝ) (ecc : o.e ≤ 1/16) :
    |o.halley m (m-o.y)-o.phase m| ≤ 1/75*o.e^3 := by
  apply o.first_with m (by linarith) _ (by norm_num)
  intro D A low circle
  unfold den
  have le := mul_le_mul_of_nonneg_left ecc (by linarith : 0 ≤ D)
  linarith [sq_nonneg (1-D),sq_nonneg (D-15/16),pow_le_pow_left₀ o.nonneg ecc 2]

end Principles.Ellipse



