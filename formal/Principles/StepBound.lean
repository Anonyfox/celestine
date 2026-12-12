import Principles.Coupled
import Principles.Barrier

/-! A validated step criterion for the entire resolved real equation,
    forward or backward. A homogeneous sup norm is used on components
    expressed in the fixed AU/day system. -/
noncomputable section
namespace Principles.Resolved.Flow
open Set Metric
variable {ι : Type} [Fintype ι] [DecidableEq ι] {m : Model ι}

/-- The whole Jacobian, including all cross-body and spin couplings,
    is bounded on every compact collision-free subset. -/
theorem finite_variation (m : Model ι) {s : Set (Config ι)} (cp : IsCompact s)
    (clear : ∀ x ∈ s, Separated x) :
    ∃ K : ℝ, 0 ≤ K ∧ ∀ x ∈ s, ‖fderiv ℝ (rhs m) x‖ ≤ K := by
  have c : ContinuousOn (fun x => ‖fderiv ℝ (rhs m) x‖) s := by
    intro x hx
    exact (((regular m (clear x hx)).fderiv_right (m := 0)
      (by simp)).continuousAt.norm).continuousWithinAt
  obtain ⟨K,h⟩ := cp.bddAbove_image c
  exact ⟨max 0 K,le_max_left ..,fun x hx => (h (mem_image_of_mem _ hx)).trans (le_max_right ..)⟩

/-- All tube tests refer to the proposed path y and the model.
    There is no premise that the unknown exact path is in the tube. -/
structure Trial (m : Model ι) (a b : ℝ) (y v : ℝ → Config ι) (R K ε : ℝ) : Prop where
  size : 0 < R
  constant : 0 ≤ K
  defect : 0 ≤ ε
  slope : ∀ t ∈ uIcc a b, HasDerivAt y (v t) t
  residual : ∀ t ∈ uIcc a b, ‖rhs m (y t)-v t‖ ≤ ε
  clear : ∀ t ∈ uIcc a b, ∀ z ∈ closedBall (y t) R, Separated z
  jacobian : ∀ t ∈ uIcc a b, ∀ z ∈ closedBall (y t) R, ‖fderiv ℝ (rhs m) z‖ ≤ K

variable {a b R K ε : ℝ} {y v : ℝ → Config ι}

theorem Trial.step (h : Trial m a b y v R K ε) {x : ℝ → Config ι}
    (exactPath : ∀ t ∈ uIcc a b, HasDerivWithinAt x (rhs m (x t)) (uIcc a b) t)
    (small : ‖x a-y a‖+(K*R+ε)* |b-a| < R) :
    ∀ t ∈ uIcc a b, ‖x t-y t‖ < R := by
  let e (t : ℝ) := x t-y t
  let d (t : ℝ) := rhs m (x t)-v t
  have diff (t : ℝ) (ht : t ∈ uIcc a b) : HasDerivWithinAt e (d t) (uIcc a b) t :=
    (exactPath t ht).sub (h.slope t ht).hasDerivWithinAt
  have nn := add_nonneg (mul_nonneg h.constant h.size.le) h.defect
  have start : 0 < R-‖e a‖ := sub_pos.mpr
    (lt_of_le_of_lt (le_add_of_nonneg_right (mul_nonneg nn (abs_nonneg _))) small)
  have c : ContinuousOn (fun t => R-‖e t‖) (uIcc a b) :=
    continuousOn_const.sub (show ContinuousOn e (uIcc a b) from
      fun t ht => (diff t ht).continuousWithinAt).norm
  suffices ∀ t ∈ uIcc a b, 0 < R-‖e t‖ from fun t ht => sub_pos.mp (this t ht)
  apply Orbit.no_exit c start
  intro t ht inside
  have sub : uIcc a t ⊆ uIcc a b := uIcc_subset_uIcc left_mem_uIcc ht
  have bound (u : ℝ) (hu : u ∈ uIcc a t) : ‖d u‖ ≤ K*R+ε := by
    have le : ‖x u-y u‖ ≤ R := sub_nonneg.mp (inside u hu)
    have mem : x u ∈ closedBall (y u) R := by rw [mem_closedBall,dist_eq_norm]; exact le
    have lip := variation (convex_closedBall (y u) R) (h.clear u (sub hu))
      (h.jacobian u (sub hu)) (mem_closedBall_self h.size.le) mem
    exact (norm_sub_le_norm_sub_add_norm_sub _ (rhs m (y u)) _).trans
      (add_le_add (lip.trans (mul_le_mul_of_nonneg_left le h.constant)) (h.residual u (sub hu)))
  have diffNorm := (convex_uIcc a t).norm_image_sub_le_of_norm_hasDerivWithin_le
    (fun u hu => (diff u (sub hu)).mono sub) bound left_mem_uIcc right_mem_uIcc
  rw [Real.norm_eq_abs] at diffNorm
  have dsmall := diffNorm.trans (mul_le_mul_of_nonneg_left (abs_sub_left_of_mem_uIcc ht) nn)
  have eq := norm_sub_norm_le (e t) (e a)
  change ‖e a‖ + _ < R at small
  linarith

end Principles.Resolved.Flow
