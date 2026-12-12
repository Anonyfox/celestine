import Principles.Sky
import Principles.Stability

/-! Connect the Cartesian error allowance to a measured direction.
    The acute-angle domain is inferred from the candidate and the error.
    Length and angular tolerance are expressed in the same frame and radians. -/
noncomputable section
namespace Principles

def cross (p q : Vec) : Vec := ![p 1*q 2-p 2*q 1,p 2*q 0-p 0*q 2,area p q]

theorem lagrange (p q : Vec) :
    length (cross p q)^2 + dot p q^2 = length p^2*length q^2 := by
  simp [length_sq,cross,dot,area,Fin.sum_univ_succ]
  ring

def acuteAngle (p q : Vec) := Real.arctan (length (cross p q)/dot p q)

/-- A cheap test against a specified angular tolerance with tangent k.
    Both sides use only products and sums in the predicate. -/
theorem inside_cone (p q : Vec) (forward : 0 < dot p q) (k : ℝ) (nn : 0 ≤ k) :
    acuteAngle p q ≤ Real.arctan k ↔
      dot (cross p q) (cross p q) ≤ (k*dot p q)^2 := by
  rw [acuteAngle,Real.arctan_le_arctan_iff,div_le_iff₀ forward,← length_sq]
  exact (sq_le_sq₀ (Real.sqrt_nonneg _) (by positivity)).symm

/-- Sharp tangent-cone error. q is the candidate and p is unknown
    except for its Euclidean distance to q. -/
theorem direction (p q : Vec) {E : ℝ} (close : length (p-q) ≤ E) (small : E < length q) :
    0 < dot p q ∧ acuteAngle p q ≤ Real.arctan (E/Real.sqrt (length q^2-E^2)) := by
  have en : 0 ≤ E := le_trans (Real.sqrt_nonneg _) close
  have gap : 0 < length q^2-E^2 := by nlinarith
  have h := pow_le_pow_left₀ (show 0 ≤ length (p-q) from Real.sqrt_nonneg _) close 2
  rw [norm2] at h
  have front : 0 < dot p q := by nlinarith [sq_nonneg (length p)]
  have perp : length (cross p q)^2 ≤ E^2*length p^2 := by
    linarith [lagrange p q,sq_nonneg (length p^2-dot p q),
      mul_le_mul_of_nonneg_right h (sq_nonneg (length p))]
  refine ⟨front,?_⟩
  have pos := Real.sqrt_pos.mpr gap
  rw [inside_cone p q front _ (by positivity),← length_sq,mul_pow,div_pow,Real.sq_sqrt gap.le,
    div_mul_eq_mul_div,le_div_iff₀ gap]
  linarith [mul_le_mul_of_nonneg_right perp (sq_nonneg (length q)),
    congrArg (fun x => E^2*x) (lagrange p q)]

theorem area_bound (p q : Vec) : |area p q| ≤ length p*length q := by
  have pos : 0 ≤ length p*length q := by unfold length; positivity
  have h : area p q^2 ≤ length (cross p q)^2 := by
    rw [length_sq]
    simp [dot,cross,Fin.sum_univ_succ,sq]
    nlinarith [sq_nonneg (p 1*q 2-p 2*q 1),sq_nonneg (p 2*q 0-p 0*q 2)]
  rw [← sq_le_sq₀ (abs_nonneg _) pos,sq_abs,mul_pow]
  linarith [lagrange p q,sq_nonneg (dot p q)]

/-- Gives an abstention margin for retrograde classification. q and u
    are the predicted position and velocity in the observation frame. -/
theorem area_error (p q v u : Vec) {E B : ℝ}
    (position : length (p-q) ≤ E) (velocity : length (v-u) ≤ B) :
    |area p v-area q u| ≤ E*(length u+B)+length q*B := by
  have enlarge : length v ≤ length u+B := by
    linarith [(abs_le.mp (reverse_triangle v u)).2]
  have nn (a : Vec) : 0 ≤ length a := Real.sqrt_nonneg _
  rw [show area p v-area q u = area (p-q) v+area q (v-u) by
    simp only [area,Pi.sub_apply]; ring]
  exact (abs_add_le ..).trans (add_le_add
    ((area_bound ..).trans (mul_le_mul position enlarge (nn _) ((nn _).trans position)))
    ((area_bound ..).trans (mul_le_mul_of_nonneg_left velocity (nn _))))

end Principles
