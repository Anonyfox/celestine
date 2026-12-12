import Principles.StepBound

/-! A constructive specification for choosing a certified span.
    Apply Picard–Lindelöf to the error, not the fast orbital motion.
    Inputs are the trial curve, its defect, a Jacobian bound and
    a neighbourhood free of collisions. No exact orbit is assumed. -/
noncomputable section
namespace Principles.Resolved.Flow
open Set Metric
open scoped NNReal
variable {ι : Type} [Fintype ι] [DecidableEq ι] {m : Model ι}
    {a b R K ε : ℝ} {y v : ℝ → Config ι}

theorem Trial.enclose (h : Trial m a b y v R K ε) (smooth : ContinuousOn v (uIcc a b))
    (seed : Config ι) (fits : ‖seed-y a‖+(K*R+ε)* |b-a| < R) :
    ∃ x : ℝ → Config ι, x a = seed ∧ ∀ t ∈ uIcc a b,
      HasDerivWithinAt x (rhs m (x t)) (uIcc a b) t ∧ ‖x t-y t‖ < R ∧ Separated (x t) := by
  let f (t : ℝ) (z : Config ι) := rhs m (y t+z)-v t
  let L : ℝ≥0 := ⟨K*R+ε,add_nonneg (mul_nonneg h.constant h.size.le) h.defect⟩
  let t₀ : Icc (a ⊓ b) (a ⊔ b) := ⟨a,left_mem_uIcc⟩
  have shift (t : ℝ) (z : Config ι) (hz : z ∈ closedBall 0 R) : y t+z ∈ closedBall (y t) R := by
    simpa [mem_closedBall,dist_eq_norm] using hz
  have lip (t : ℝ) (ht : t ∈ uIcc a b) : LipschitzOnWith ⟨K,h.constant⟩ (f t) (closedBall 0 R) := by
    refine LipschitzOnWith.of_dist_le_mul fun p hp q hq => ?_
    have d := variation (convex_closedBall (y t) R) (h.clear t ht) (h.jacobian t ht)
      (shift t q hq) (shift t p hp)
    simpa [f,dist_eq_norm] using d
  have pl : IsPicardLindelof f t₀ 0 ⟨R,h.size.le⟩ ‖seed-y a‖₊ L ⟨K,h.constant⟩ := by
    constructor
    · exact lip
    · intro z hz t ht
      have c : ContinuousAt (fun u => y u+z) t := (h.slope t ht).continuousAt.add_const z
      exact (((regular m (h.clear t ht _ (shift t z hz))).continuousAt.comp (f := fun u => y u+z) c).continuousWithinAt).sub
        (smooth t ht)
    · intro t ht z hz
      have d := (lip t ht).dist_le_mul z hz 0 (mem_closedBall_self h.size.le)
      have bound : ‖f t z-f t 0‖ ≤ K*R := by
        simpa [dist_eq_norm] using d.trans
          (mul_le_mul_of_nonneg_left (mem_closedBall.mp hz) h.constant)
      have base : ‖f t 0‖ ≤ ε := by simpa [f] using h.residual t ht
      exact (sub_le_iff_le_add.mp ((norm_sub_norm_le (f t z) (f t 0)).trans bound)).trans
        (add_le_add le_rfl base)
    · change (K*R+ε)*max ((a ⊔ b)-a) (a-(a ⊓ b)) ≤ R-‖seed-y a‖
      have eq : max ((a ⊔ b)-a) (a-(a ⊓ b)) = |b-a| := by
        rcases le_total a b with le|le
        · rw [sup_eq_right.mpr le,inf_eq_left.mpr le,sub_self,
            max_eq_left (sub_nonneg.mpr le),abs_of_nonneg (sub_nonneg.mpr le)]
        · rw [sup_eq_left.mpr le,inf_eq_right.mpr le,sub_self,
            max_eq_right (sub_nonneg.mpr le),abs_of_nonpos (sub_nonpos.mpr le)]
          ring
      rw [eq]; linarith
  obtain ⟨e,init,de⟩ := pl.exists_eq_forall_mem_Icc_hasDerivWithinAt
    (x := seed-y a) (by simp [mem_closedBall,dist_eq_norm])
  let x (t : ℝ) := y t+e t
  have start : x a = seed := by change e a = _ at init; simp [x,init]
  have d (t : ℝ) (ht : t ∈ uIcc a b) :
      HasDerivWithinAt x (rhs m (x t)) (uIcc a b) t := by
    simpa only [x,f,add_sub_cancel] using (h.slope t ht).hasDerivWithinAt.add (de t ht)
  have bound := h.step d (by rwa [start])
  exact ⟨x,start,fun t ht => ⟨d t ht,bound t ht,h.clear t ht _ (by
    rw [mem_closedBall,dist_eq_norm]; exact (bound t ht).le)⟩⟩

end Principles.Resolved.Flow
