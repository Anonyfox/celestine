import Principles.Relativity
import Principles.Residual

/-! Solar sensitivity to both errors. Separating variation of the field
    from that of the velocity gives the spectral bound 4U+3|v|². -/
noncomputable section
namespace Principles.Solar
open Control

def applyTo (U : ℝ) (v F : Vec) : Vec :=
  fun i => (4*U-dot v v)*F i+4*dot F v*v i

theorem spectral (U : ℝ) (v F : Vec) (hu : 0 ≤ U) :
    length (applyTo U v F) ≤ (4*U+3*dot v v)*length F := by
  have vv : 0 ≤ dot v v := by rw [← length_sq]; positivity
  have ff : 0 ≤ length F := Real.sqrt_nonneg _
  have cs := pow_le_pow_left₀ (abs_nonneg _) (cauchy F v) 2
  rw [sq_abs,mul_pow,length_sq,length_sq] at cs
  have sq : length (applyTo U v F)^2 ≤ ((4*U+3*dot v v)*length F)^2 := by
    rw [length_sq (applyTo U v F)]
    unfold applyTo
    rw [gram,mul_pow _ (length F),length_sq]
    linarith [mul_le_mul_of_nonneg_left cs (show 0 ≤ 32*U+8*dot v v by positivity)]
  nlinarith [show 0 ≤ (4*U+3*dot v v)*length F by positivity]

theorem formula (μ c : ℝ) (p v : Vec) :
    correction μ c p v = fun k => (-1/c^2)*applyTo (μ/length p) v (field μ p) k := by
  funext k
  unfold applyTo
  rw [work]
  unfold field correction
  ring

theorem norm_add (u v : Vec) : length (u+v) ≤ length u+length v := by
  simpa only [sub_neg_eq_add,length_neg] using triangle u (-v)

theorem change_velocity (U T : ℝ) (v u F : Vec) (W : ℝ)
    (hv : length v ≤ W) (hu : length u ≤ W) :
    length (applyTo U v F-applyTo T u F) ≤
      (4*|U-T|+10*W*length (v-u))*length F := by
  have fnn : 0 ≤ length F := Real.sqrt_nonneg _
  have nv : 0 ≤ length v := Real.sqrt_nonneg _
  have nu : 0 ≤ length u := Real.sqrt_nonneg _
  have nd : 0 ≤ length (v-u) := Real.sqrt_nonneg _
  have diff : |dot v v-dot u u| ≤ 2*W*length (v-u) := by
    rw [← length_sq,← length_sq,sq_sub_sq,mul_comm (length v+length u),
      abs_mul,abs_of_nonneg (add_nonneg nv nu)]
    rw [mul_comm (2*W)]
    exact mul_le_mul (reverse_triangle _ _) (by linarith) (by positivity) nd
  have main : |4*(U-T)-(dot v v-dot u u)| ≤ 4*|U-T|+2*W*length (v-u) := by
    apply (abs_sub ..).trans
    rw [abs_mul,abs_of_pos (by norm_num : (0:ℝ) < 4)]
    exact add_le_add le_rfl diff
  let a : Vec := fun k => (4*(U-T)-(dot v v-dot u u))*F k
  let b : Vec := fun k => (4*dot F v)*(v-u) k
  let d : Vec := fun k => (4*dot F (v-u))*u k
  have eq : applyTo U v F-applyTo T u F = a+b+d := by
    have hh : dot F (v-u) = dot F v-dot F u := by simp [dot,mul_sub,Finset.sum_sub_distrib]
    funext k
    simp only [a,b,d,applyTo,Pi.sub_apply,Pi.add_apply,hh]
    ring
  rw [eq]
  apply (norm_add ..).trans
  apply (add_le_add (norm_add a b) le_rfl).trans
  unfold a b d
  rw [scaled,scaled,scaled,abs_mul,abs_mul,abs_of_pos (by norm_num : (0:ℝ) < 4)]
  have vv := (cauchy F v).trans (mul_le_mul_of_nonneg_left hv fnn)
  have uu := mul_le_mul (cauchy F (v-u)) hu nu (mul_nonneg fnn nd)
  linarith [mul_le_mul_of_nonneg_right main fnn,mul_le_mul_of_nonneg_right vv nd]

end Principles.Solar
