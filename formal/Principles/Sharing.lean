import Principles.System

/-! No second pass for reverse pairs, at any derivative order. -/
noncomputable section
namespace Principles.Taylor
open Finset
variable {ι : Type}

theorem reverse_distance (p : Positions ι) (i j : ι) :
    distance2 p i j = distance2 p j i := by
  funext n t
  apply sum_congr rfl
  intro k _
  apply sum_congr rfl
  intro l _
  unfold axis
  ring

/-- Only one triangular half of a square convolution needs evaluating. -/
theorem square (f : Series) (n : ℕ) (t : ℝ) :
    product f f n t = 2 * (∑ l ∈ range ((n+1)/2), f l t*f (n-l) t) +
      if n % 2 = 0 then (f (n/2) t)^2 else 0 := by
  let k := (n+1)/2
  let term := fun l => f l t*f (n-l) t
  have eq : n+1 = (n+1-k)+k := by omega
  have rev : (∑ l ∈ range k, term (n+1-k+l)) = ∑ l ∈ range k, term l := by
    rw [← sum_range_reflect term k]
    apply sum_congr rfl
    intro l hl
    have := mem_range.mp hl
    unfold term
    rw [show n-(k-1-l) = n+1-k+l by omega,show n-(n+1-k+l) = k-1-l by omega,mul_comm]
  change ∑ l ∈ range (n+1), term l = 2*(∑ l ∈ range k, term l) + _
  rw [eq,sum_range_add,rev]
  split
  · rw [show n+1-k = k+1 by omega,sum_range_succ]
    have e : term k = (f (n/2) t)^2 := by
      unfold term
      rw [show n-k = n/2 by omega,show k = n/2 by omega,sq]
    rw [e]
    ring
  · rw [show n+1-k = k by omega]
    ring

namespace Kinematics
variable {S : Set ℝ} {μ : ι → ℝ} {p : Positions ι} {w : Weights ι} (h : Kinematics S p w)
include h

theorem reverse_weight (i j : ι) (d : i ≠ j) (n : ℕ) {t : ℝ} (ht : t ∈ S) :
    w i j n t = w j i n t := by
  refine unique h.domain (h.regular i j d) (h.regular j i d.symm) ?_ n ht
  intro s hs
  rw [h.start i j d s hs,h.start j i d.symm s hs,← length_neg,neg_sub]

theorem share (i j : ι) (d : i ≠ j) (n : ℕ) (k : Fin 3) {t : ℝ} (ht : t ∈ S) :
    let b := product (axis p i j k) (w i j) n t
    scale (-μ j) (product (axis p i j k) (w i j)) n t = -μ j*b ∧
    scale (-μ i) (product (axis p j i k) (w j i)) n t = μ i*b := by
  refine ⟨rfl,?_⟩
  have eq : product (axis p j i k) (w j i) n t = -product (axis p i j k) (w i j) n t := by
    rw [product,product,← sum_neg_distrib]
    apply sum_congr rfl
    intro l _
    rw [h.reverse_weight j i d.symm _ ht]
    unfold axis
    ring
  rw [scale,eq,neg_mul_neg]

end Kinematics
end Principles.Taylor
