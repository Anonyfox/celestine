import Principles.Defect

/-! Evaluate the defect without bounding a reciprocal square root by
    high-order interval arithmetic. The auxiliary approximation w ≥ 0
    is arbitrary. In particular w=0 certifies the cost of omitting a pair. -/
noncomputable section
namespace Principles.Control
open Finset

theorem scaled (a : ℝ) (p : Vec) : length (fun k => a*p k) = |a| * length p := by
  have sq : dot (fun k => a*p k) (fun k => a*p k) = a^2*dot p p := by
    rw [dot,dot,mul_sum]
    apply sum_congr rfl
    intro k _
    ring
  unfold length
  rw [sq,Real.sqrt_mul (sq_nonneg _),Real.sqrt_sq_eq_abs]

def approximate (μ w : ℝ) (p : Vec) : Vec := fun k => -μ*w*p k
def penalty (μ w : ℝ) (p : Vec) :=
  |μ| / dot p p * |1-(dot p p)^3*w^2|

theorem inverse_residual (μ w : ℝ) (p : Vec) (hp : 0 < length p) (hw : 0 ≤ w) :
    length (field μ p-approximate μ w p) ≤ penalty μ w p := by
  let r := length p
  have eq : field μ p-approximate μ w p =
      fun k => (-μ*(1-r^3*w)/r^3)*p k := by
    funext k
    unfold r
    simp only [Pi.sub_apply,field,approximate]
    field_simp
    ring
  have pos : 0 < r := hp
  have h : |1-r^3*w| ≤ |1-(r^2)^3*w^2| := by
    rw [show 1-(r^2)^3*w^2 = (1-r^3*w)*(1+r^3*w) by ring,
      abs_mul,abs_of_pos (show 0 < 1+r^3*w by positivity)]
    exact le_mul_of_one_le_right (abs_nonneg _) (by
      linarith [show 0 ≤ r^3*w by positivity])
  rw [eq,scaled,abs_div,abs_of_pos (pow_pos pos _),abs_mul,abs_neg,penalty,← length_sq]
  apply le_trans _ (mul_le_mul_of_nonneg_left h (div_nonneg (abs_nonneg μ) (sq_nonneg r)))
  change _ * r ≤ _
  apply le_of_eq
  field_simp

variable {ι : Type} [Fintype ι] [DecidableEq ι]

def reduced (μ : ι → ℝ) (w : ι → ι → ℝ) (q : ι → Vec) (i : ι) :=
  ∑ j ∈ univ.erase i, approximate (μ j) (w i j) (q i-q j)

theorem residual (μ : ι → ℝ) (w : ι → ι → ℝ) (q : ι → Vec) (i : ι) (a : Vec)
    (ok : ∀ j, j ≠ i → 0 < length (q i-q j) ∧ 0 ≤ w i j) :
    length (force μ q i-a) ≤
      (∑ j ∈ univ.erase i, penalty (μ j) (w i j) (q i-q j)) + length (reduced μ w q i-a) := by
  have split := triangle (force μ q i-reduced μ w q i) (a-reduced μ w q i)
  rw [sub_sub_sub_cancel_right,← length_neg (a-reduced μ w q i),neg_sub] at split
  apply split.trans (add_le_add _ le_rfl)
  rw [vector_force,reduced,← sum_sub_distrib]
  apply (length_sum ..).trans
  apply sum_le_sum
  intro j hj
  obtain ⟨pos,sign⟩ := ok j (mem_erase.mp hj).1
  exact inverse_residual _ _ _ pos sign

/-- A finite polynomial sup bound on either side of the centre.
    Combine coefficients before taking absolute values. -/
theorem envelope (f : ℕ → ℝ) (n : ℕ) {t H : ℝ} (inside : |t| ≤ H) :
    |∑ k ∈ range n, f k*t^k| ≤ ∑ k ∈ range n, |f k| * H^k := by
  apply (abs_sum_le_sum_abs ..).trans
  apply sum_le_sum
  intro k _
  rw [abs_mul,abs_pow]
  exact mul_le_mul_of_nonneg_left (pow_le_pow_left₀ (abs_nonneg _) inside k) (abs_nonneg _)

end Principles.Control
