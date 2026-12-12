import Principles.Transport
import Principles.Perturbation
import Mathlib.MeasureTheory.Integral.IntervalIntegral.FundThmCalculus
import Mathlib.Topology.Order.ProjIcc

/-! Transport on an elliptic segment, forwards or backwards. θ is only
    a proof witness. Predicting the endpoint never requires its integral. -/
noncomputable section
namespace Principles.Orbit
open Set Transport

def Arc (μ : ℝ) (s : ℝ → State) (f : ℝ → Vec) (a b : ℝ) :=
  ∀ t ∈ uIcc a b, Motion μ s (f t) t

namespace Arc
variable {μ a b : ℝ} {s : ℝ → State} {f : ℝ → Vec} (h : Arc μ s f a b)
include h

theorem primitive :
    ∃ θ : ℝ → ℝ, ∀ t ∈ uIcc a b, HasDerivAt θ (omega μ (s t)) t := by
  let w := fun t => omega μ (s t)
  have hc : ContinuousOn w (uIcc a b) := by
    intro t ht
    have d := h t ht
    exact (d.scale_rate.continuousAt.div d.radius.continuousAt
      d.bound.separated.ne').continuousWithinAt
  have le : min a b ≤ max a b := min_le_max
  let W := (uIcc a b).restrict w ∘ projIcc (min a b) (max a b) le
  have hw : Continuous W := (continuousOn_iff_continuous_restrict.mp hc).comp continuous_projIcc
  refine ⟨fun u => ∫ t in a..u, W t,fun t ht => ?_⟩
  have eq : omega μ (s t) = W t := by
    unfold W
    rw [Function.comp_apply,projIcc_of_mem le ht]
    rfl
  rw [eq]
  exact intervalIntegral.integral_hasDerivAt_right (hw.intervalIntegrable _ _)
    hw.aestronglyMeasurable.stronglyMeasurableAtFilter hw.continuousAt

theorem start : (s a).Bound μ := (h a left_mem_uIcc).bound
theorem finish : (s b).Bound μ := (h b right_mem_uIcc).bound

variable {θ : ℝ → ℝ} (rate : ∀ t ∈ uIcc a b, HasDerivAt θ (omega μ (s t)) t)
include rate

theorem shape {B : ℝ} (pos : 0 ≤ B)
    (bound : ∀ t ∈ uIcc a b, dx μ (s t) (f t)^2+dy μ (s t) (f t)^2 ≤ B^2) :
    (X μ (s b)-left (X μ (s a)) (Y μ (s a)) (θ b-θ a))^2 +
    (Y μ (s b)-right (X μ (s a)) (Y μ (s a)) (θ b-θ a))^2 ≤ (B*|b-a|)^2 := by
  apply rotate (p := fun t => X μ (s t)) (q := fun t => Y μ (s t)) pos
  intro t ht
  have d := (h t ht).shape_rates
  exact ⟨_,_,_,rate t ht,d.1,d.2,bound t ht⟩

end Arc
end Principles.Orbit
