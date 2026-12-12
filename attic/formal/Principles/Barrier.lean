import Principles.Response

/-! From a uniform perturbing acceleration to certified instantaneous
    element bounds. A first-exit argument needs no state samples. -/
noncomputable section
namespace Principles.Orbit
open Real Set Transport

theorem no_exit {a b : ℝ} {m : ℝ → ℝ} (hc : ContinuousOn m (uIcc a b))
    (start : 0 < m a)
    (step : ∀ t ∈ uIcc a b, (∀ u ∈ uIcc a t, 0 ≤ m u) → 0 < m t) :
    ∀ t ∈ uIcc a b, 0 < m t := by
  have zero {t : ℝ} (ht : t ∈ uIcc a b) (bad : m t ≤ 0) :
      ∃ y ∈ uIcc a t, m y = 0 :=
    intermediate_value_uIcc (hc.mono (uIcc_subset_uIcc left_mem_uIcc ht))
      (mem_uIcc.mpr (.inr ⟨bad,start.le⟩))
  intro t ht
  by_contra! bad
  let S := uIcc a b ∩ m ⁻¹' {0}
  obtain ⟨y,hy,eq⟩ := zero ht bad
  have ne : S.Nonempty := ⟨y,uIcc_subset_uIcc left_mem_uIcc ht hy,eq⟩
  have cp : IsCompact S := isCompact_uIcc.of_isClosed_subset
    (hc.preimage_isClosed_of_isClosed isClosed_Icc isClosed_singleton) inter_subset_left
  obtain ⟨z,hz,near⟩ := cp.exists_isMinOn ne (show ContinuousOn (fun u => |u-a|) S by
    fun_prop)
  have no : 0 < m z := by
    apply step z hz.1
    intro u hu
    by_contra! neg
    obtain ⟨v,hv,eq⟩ := zero (uIcc_subset_uIcc left_mem_uIcc hz.1 hu) neg.le
    have le : |z-a| ≤ |v-a| :=
      near ⟨uIcc_subset_uIcc left_mem_uIcc hz.1
        (uIcc_subset_uIcc left_mem_uIcc hu hv),eq⟩
    have small := abs_sub_left_of_mem_uIcc hu
    have dif : v ≠ u := by rintro rfl; linarith
    rcases mem_uIcc.mp hv with ⟨l,r⟩|⟨l,r⟩
    · rw [abs_of_nonneg (sub_nonneg.mpr l)] at le
      rw [abs_of_nonneg (sub_nonneg.mpr (l.trans r))] at small
      linarith [r.lt_of_ne dif]
    · rw [abs_of_nonpos (sub_nonpos.mpr r)] at le
      rw [abs_of_nonpos (sub_nonpos.mpr (l.trans r))] at small
      linarith [l.lt_of_ne dif.symm]
  exact no.ne' hz.2

theorem relative_speed {s : State} {μ E V : ℝ} (h : s.Bound μ)
    (e : h.shape.e ≤ E) (vp : 0 ≤ V) (v : 1+E ≤ V^2*(1-E)) :
    length s.v ≤ V*σ μ s := by
  have hr : 1-E ≤ h.shape.x := by
    have k := h.shape.lower 0
    simp [Ellipse.radius] at k; linarith
  rw [← sq_le_sq₀ (show 0 ≤ length s.v from sqrt_nonneg _) (mul_nonneg vp (positive h).le),
    length_sq,h.kinetic,scale h,mul_pow V,mul_comm (V^2)]
  apply mul_le_mul_of_nonneg_left _ (sq_nonneg _)
  rw [sub_le_iff_le_add,div_le_iff₀ h.shape.initial]
  linarith [mul_le_mul_of_nonneg_left hr (sq_nonneg V)]

theorem work_speed {s : State} {μ V F : ℝ} (h : s.Bound μ) (f : Vec)
    (v : length s.v ≤ V*σ μ s) (vp : 0 ≤ V) (force : length f ≤ F) :
    |k μ s f| * σ μ s ≤ V*F := by
  have pos := positive h
  have le := (cauchy s.v f).trans (mul_le_mul v force (sqrt_nonneg _) (mul_nonneg vp pos.le))
  rw [k,abs_div,abs_of_pos (pow_pos pos 2),div_mul_eq_mul_div,div_le_iff₀ (pow_pos pos 2)]
  linarith [mul_le_mul_of_nonneg_right le pos.le]

namespace Arc
variable {μ a b : ℝ} {s : ℝ → State} {f : ℝ → Vec} (h : Arc μ s f a b)
include h

theorem eccentricity {U : ℝ} (up : 0 ≤ U)
    (force : ∀ t ∈ uIcc a b, length (f t)/σ μ (s t) ≤ U) :
    h.finish.shape.e ≤ h.start.shape.e+2*U*|b-a| := by
  obtain ⟨θ,d⟩ := h.primitive
  have e := h.shape d (show 0 ≤ 2*U by positivity) fun t ht =>
    (eccentricity_force (h t ht).bound (f t)).trans
      (pow_le_pow_left₀ (mul_nonneg (by norm_num)
        (div_nonneg (sqrt_nonneg _) (positive (h t ht).bound).le))
        (mul_le_mul_of_nonneg_left (force t ht) (by norm_num)) 2)
  have p := h.start.shape.nonneg
  rw [← sq_le_sq₀ h.finish.shape.nonneg (by positivity),← shape_norm h.finish]
  apply project
  intro x y unit
  let z := θ b-θ a
  let l := left (X μ (s a)) (Y μ (s a)) z
  let q := right (X μ (s a)) (Y μ (s a)) z
  have b1 := dual e unit (by positivity)
  have b2 := dual (p := l) (q := q) (by unfold l q; rw [Transport.norm,shape_norm h.start]) unit p
  convert (abs_add_le ..).trans (add_le_add b2 b1) using 2
  unfold l q z; ring

end Arc
end Principles.Orbit

