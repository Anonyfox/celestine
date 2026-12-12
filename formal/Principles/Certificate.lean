import Principles.Control

/-! A sufficient certificate for a complete step. Each body may have a
    different allowance. The acceleration estimate only needs to hold
    inside those allowances. A first-exit proof removes that hypothesis
    from the conclusion. -/
noncomputable section
namespace Principles.Control
open Set
variable {ι : Type} [Finite ι] {x y : ℝ} {r v a : ι → ℝ → Vec}

/-- Any differentiable candidate whose velocity is its derivative.
    r and v are its position and velocity errors, a the acceleration
    error. Angular observables still need a separate projection bound. -/
theorem joint (dr : ∀ i, Rate (r i) (v i) x y) (dv : ∀ i, Rate (v i) (a i) x y)
    (E V A : ι → ℝ) (nn : ∀ i, 0 ≤ A i)
    (control : ∀ t ∈ uIcc x y, (∀ i, length (r i t) < E i ∧ length (v i t) < V i) → ∀ i, length (a i t) ≤ A i)
    (speed : ∀ i, length (v i x)+|y-x| * A i < V i)
    (small : ∀ i, length (r i x)+|y-x| *length (v i x)+|y-x|^2/2*A i < E i) :
    ∀ t ∈ uIcc x y, ∀ i, length (r i t) < E i ∧
      length (v i t) ≤ length (v i x)+|t-x| *A i := by
  let bad := ⋃ i, {t ∈ uIcc x y | E i ≤ length (r i t)} ∪
    {t ∈ uIcc x y | V i ≤ length (v i t)}
  have sub : bad ⊆ uIcc x y := iUnion_subset fun _ _ ht => ht.elim (fun h => h.1) (fun h => h.1)
  have safe (u : ℝ) (hu : u ∈ uIcc x y) (i : ι) : length (r i u) < E i ∧ length (v i u) < V i := by
    by_contra e
    have split : E i ≤ length (r i u) ∨ V i ≤ length (v i u) := by
      by_cases h : length (r i u) < E i
      · exact Or.inr (le_of_not_gt fun h' => e ⟨h,h'⟩)
      exact Or.inl (le_of_not_gt h)
    have nonempty : bad.Nonempty := ⟨u,mem_iUnion.mpr ⟨i,split.imp (fun h => ⟨hu,h⟩) (fun h => ⟨hu,h⟩)⟩⟩
    have compact : IsCompact bad := by
      apply isCompact_uIcc.of_isClosed_subset _ sub
      apply isClosed_iUnion_of_finite
      intro j
      have closed {f g : ℝ → Vec} (R : ℝ) (df : Rate f g x y) :
          IsClosed {z ∈ uIcc x y | R ≤ length (f z)} := by
        apply (show IsClosed (uIcc x y) from isClosed_Icc).isClosed_le continuousOn_const
        unfold length dot
        apply ContinuousOn.sqrt
        apply continuousOn_finset_sum
        intro k _
        have h : ContinuousOn (fun s => f s k) (uIcc x y) :=
          fun t ht => (df t ht k).continuousAt.continuousWithinAt
        exact h.mul h
      exact (closed _ (dr j)).union (closed _ (dv j))
    obtain ⟨t,ht,least⟩ := compact.exists_isMinOn nonempty
      (show ContinuousOn (fun s => |s-x|) bad from (continuous_id.sub continuous_const).abs.continuousOn)
    obtain ⟨j,big⟩ := mem_iUnion.mp ht
    have hj := sub ht
    have inside := uIcc_subset_uIcc_left hj
    have d : Rate (r j) (v j) x t := fun z hz => dr j z (inside hz)
    have f : Rate (v j) (a j) x t := fun z hz => dv j z (inside hz)
    have short : |t-x| ≤ |y-x| := by
      by_cases same : t = y
      · exact le_of_eq (by rw [same])
      exact (earlier hj same).le
    have prior (s : ℝ) (hs : s ∈ uIcc x t) (ne : s ≠ t) : length (a j s) ≤ A j := by
      apply control s (inside hs) _ j
      intro k
      have non : s ∉ bad := fun h => (earlier hs ne).not_ge (least h)
      exact ⟨lt_of_not_ge (fun h => non (mem_iUnion.mpr ⟨k,Or.inl ⟨inside hs,h⟩⟩)),
        lt_of_not_ge (fun h => non (mem_iUnion.mpr ⟨k,Or.inr ⟨inside hs,h⟩⟩))⟩
    rcases big with ⟨_,h⟩|⟨_,h⟩
    case inr =>
      exact (speed j).not_ge (h.trans ((first f prior).trans
        (add_le_add le_rfl (mul_le_mul_of_nonneg_right short (nn j)))))
    have high := h.trans (second d f (nn j) prior)
    have vel := mul_le_mul_of_nonneg_right short
      (show 0 ≤ length (v j x) from Real.sqrt_nonneg _)
    have acc := mul_le_mul_of_nonneg_right (pow_le_pow_left₀ (abs_nonneg _) short 2) (nn j)
    linarith [small j]
  intro t ht i
  exact ⟨(safe t ht i).1, first (fun s hs => dv i s (uIcc_subset_uIcc_left ht hs))
    (fun s hs _ => control s (uIcc_subset_uIcc_left ht hs) (safe s (uIcc_subset_uIcc_left ht hs)) i)⟩

theorem certify (dr : ∀ i, Rate (r i) (v i) x y) (dv : ∀ i, Rate (v i) (a i) x y)
    (E A : ι → ℝ) (nn : ∀ i, 0 ≤ A i)
    (control : ∀ t ∈ uIcc x y, (∀ i, length (r i t) < E i) → ∀ i, length (a i t) ≤ A i)
    (small : ∀ i, length (r i x)+|y-x| *length (v i x)+|y-x|^2/2*A i < E i) :
    ∀ t ∈ uIcc x y, ∀ i, length (r i t) < E i ∧
      length (v i t) ≤ length (v i x)+|t-x| *A i := by
  exact joint dr dv E (fun i => length (v i x)+|y-x| * A i+1) A nn
    (fun t ht h => control t ht (fun i => (h i).1)) (fun _ => by linarith) small

end Principles.Control
