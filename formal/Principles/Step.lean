import Principles.Certificate
import Principles.Residual

/-! Compose the local certificate. No reference trajectory occurs in
    the inequalities other than the initial errors. -/
noncomputable section
namespace Principles.Control
open Set Finset
variable {ι : Type} [Fintype ι] [DecidableEq ι]

def sensitivity (f : (ι → State) → ι → Vec) (q : ι → State) (E V B : ι → ℝ) :=
  ∀ p : ι → State, (∀ i, length ((p i).p-(q i).p) < E i ∧ length ((p i).v-(q i).v) < V i) →
    ∀ i, length (f p i-f q i) ≤ B i

/-- An additional acceleration may depend on the velocities as well
    as the positions. Its variation must be certified on the tube. -/
theorem perturbed (μ : ι → ℝ) (x y : ℝ)
    (s q : ℝ → ι → State) (a : ℝ → ι → Vec)
    (w : ℝ → ι → ι → ℝ) (d : ι → ι → ℝ) (E A : ι → ℝ)
    (f : (ι → State) → ι → Vec) (V B : ι → ℝ)
    (variation : ∀ t ∈ uIcc x y, sensitivity f (q t) E V B)
    (orbit : ∀ t ∈ uIcc x y, ∀ i k,
      HasDerivAt (fun z => (s z i).p k) ((s t i).v k) t ∧
      HasDerivAt (fun z => (s z i).v k) (force μ (fun j => (s t j).p) i k+f (s t) i k) t)
    (candidate : ∀ t ∈ uIcc x y, ∀ i k,
      HasDerivAt (fun z => (q z i).p k) ((q t i).v k) t ∧
      HasDerivAt (fun z => (q z i).v k) (a t i k) t)
    (nn : ∀ i, 0 ≤ A i)
    (gap : ∀ t ∈ uIcc x y, ∀ i j, j ≠ i →
      0 < d i j ∧ d i j+(E i+E j) ≤ length ((q t i).p-(q t j).p) ∧ 0 ≤ w t i j)
    (budget : ∀ t ∈ uIcc x y, ∀ i, feedback μ E d i +
      ((∑ j ∈ univ.erase i, penalty (μ j) (w t i j) ((q t i).p-(q t j).p)) +
        length (reduced μ (w t) (fun j => (q t j).p) i-(a t i-f (q t) i))) + B i ≤ A i)
    (speed : ∀ i, length ((s x i).v-(q x i).v)+|y-x| * A i < V i)
    (small : ∀ i, length ((s x i).p-(q x i).p)+|y-x| * length ((s x i).v-(q x i).v)
      +|y-x|^2/2*A i < E i) :
    ∀ t ∈ uIcc x y, ∀ i, length ((s t i).p-(q t i).p) < E i ∧
      length ((s t i).v-(q t i).v) ≤ length ((s x i).v-(q x i).v)+|t-x| * A i := by
  refine joint (r := fun i t => (s t i).p-(q t i).p)
    (v := fun i t => (s t i).v-(q t i).v)
    (a := fun i t => force μ (fun j => (s t j).p) i+f (s t) i-a t i) ?_ ?_ E V A nn ?_ speed small
  · intro i t ht k
    exact ((orbit t ht) i k).1.sub (candidate t ht i k).1
  · intro i t ht k
    exact ((orbit t ht) i k).2.sub (candidate t ht i k).2
  · intro t ht inside i
    have space (j : ι) (dif : j ≠ i) := gap t ht i j dif
    apply le_trans _ (budget t ht i)
    dsimp only
    rw [show force μ (fun j => (s t j).p) i + f (s t) i - a t i =
        (force μ (fun j => (s t j).p) i - (a t i - f (q t) i)) - (f (q t) i - f (s t) i) by abel]
    apply (triangle ..).trans
    rw [← length_neg (f (q t) i - f (s t) i),neg_sub]
    apply add_le_add _ (variation t ht (s t) inside i)
    apply defect μ E d (fun j => (s t j).p) (fun j => (q t j).p) i (a t i-f (q t) i) _
      (fun j => (inside j).1) (fun j hj => ⟨(space j hj).1,(space j hj).2.1⟩)
    apply residual
    intro j hj
    have gi := space j hj
    refine ⟨?_,gi.2.2⟩
    have e (k : ι) : 0 < E k := lt_of_le_of_lt (Real.sqrt_nonneg _) ((inside k).1)
    exact lt_of_lt_of_le (add_pos gi.1 (add_pos (e i) (e j))) gi.2.1

theorem step (μ : ι → ℝ) (x y : ℝ)
    (s q : ℝ → ι → State) (a : ℝ → ι → Vec)
    (w : ℝ → ι → ι → ℝ) (d : ι → ι → ℝ) (E A : ι → ℝ)
    (orbit : ∀ t ∈ uIcc x y, dynamics μ s t)
    (candidate : ∀ t ∈ uIcc x y, ∀ i k,
      HasDerivAt (fun z => (q z i).p k) ((q t i).v k) t ∧
      HasDerivAt (fun z => (q z i).v k) (a t i k) t)
    (nn : ∀ i, 0 ≤ A i)
    (gap : ∀ t ∈ uIcc x y, ∀ i j, j ≠ i →
      0 < d i j ∧ d i j+(E i+E j) ≤ length ((q t i).p-(q t j).p) ∧ 0 ≤ w t i j)
    (budget : ∀ t ∈ uIcc x y, ∀ i, feedback μ E d i +
      ((∑ j ∈ univ.erase i, penalty (μ j) (w t i j) ((q t i).p-(q t j).p)) +
        length (reduced μ (w t) (fun j => (q t j).p) i-a t i)) ≤ A i)
    (small : ∀ i, length ((s x i).p-(q x i).p)+|y-x| * length ((s x i).v-(q x i).v)
      +|y-x|^2/2*A i < E i) :
    ∀ t ∈ uIcc x y, ∀ i, length ((s t i).p-(q t i).p) < E i ∧
      length ((s t i).v-(q t i).v) ≤ length ((s x i).v-(q x i).v)+|t-x| * A i := by
  refine perturbed μ x y s q a w d E A (fun _ _ => 0)
    (fun i => length ((s x i).v-(q x i).v)+|y-x| * A i+1) (fun _ => 0)
    ?_ ?_ candidate nn gap ?_ (fun _ => by linarith) small
  · intro t ht p _ i
    simp [length,dot]
  · intro t ht i k
    simpa using (orbit t ht).2 i k
  · simpa using budget

end Principles.Control
