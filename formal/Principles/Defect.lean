import Principles.Stability
import Principles.Interactions

/-! Bound the acceleration error using only candidate separations,
    per-body position allowances and the candidate's Newtonian defect. -/
noncomputable section
namespace Principles.Control
open Finset
variable {ι : Type}

theorem length_sum (s : Finset ι) (f : ι → Vec) :
    length (∑ j ∈ s, f j) ≤ ∑ j ∈ s, length (f j) := by
  classical
  induction s using Finset.induction_on with
  | empty => simp [length,dot]
  | @insert j s ne ih =>
    rw [sum_insert ne,sum_insert ne]
    have h := triangle (f j) (-(∑ k ∈ s, f k))
    rw [sub_neg_eq_add,length_neg] at h
    linarith

variable [Fintype ι] [DecidableEq ι]

theorem vector_force (μ : ι → ℝ) (p : ι → Vec) (i : ι) :
    force μ p i = ∑ j ∈ univ.erase i, field (μ j) (p i-p j) := by
  ext k
  rw [sum_apply]
  rfl

def feedback (μ E : ι → ℝ) (d : ι → ι → ℝ) (i : ι) :=
  ∑ j ∈ univ.erase i, 2*|μ j|/d i j^3*(E i+E j)

theorem defect (μ E : ι → ℝ) (d : ι → ι → ℝ) (p q : ι → Vec)
    (i : ι) (a : Vec) (D : ℝ)
    (within : ∀ j, length (p j-q j) < E j)
    (gap : ∀ j, j ≠ i → 0 < d i j ∧ d i j+(E i+E j) ≤ length (q i-q j))
    (residual : length (force μ q i-a) ≤ D) :
    length (force μ p i-a) ≤ feedback μ E d i + D := by
  have split := triangle (force μ p i-force μ q i) (a-force μ q i)
  rw [sub_sub_sub_cancel_right,← length_neg (a-force μ q i),neg_sub] at split
  apply split.trans (add_le_add _ residual)
  rw [vector_force,vector_force,← sum_sub_distrib]
  apply (length_sum ..).trans
  apply sum_le_sum
  intro j hj
  obtain ⟨pos,sep⟩ := gap j (mem_erase.mp hj).1
  have close : length (p i-p j-(q i-q j)) ≤ E i+E j := by
    rw [show p i-p j-(q i-q j) = p i-q i-(p j-q j) by abel]
    exact (triangle _ _).trans (add_le_add (within i).le (within j).le)
  have nn : 0 ≤ length (p i-p j-(q i-q j)) := Real.sqrt_nonneg _
  have actual : d i j ≤ length (p i-p j) := by
    linarith [(abs_le.mp (reverse_triangle (p i-p j) (q i-q j))).1]
  have estimate : d i j ≤ length (q i-q j) := by linarith
  exact (stability (μ j) _ _ _ pos actual estimate).trans
    (mul_le_mul_of_nonneg_left close (by positivity))

end Principles.Control
