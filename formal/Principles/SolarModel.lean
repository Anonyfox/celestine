import Principles.SolarError
import Principles.Step
import Principles.Solar

/-! Solar test-particle model. The Sun has zero additional acceleration.
    All other corrections use the heliocentric position and velocity.
    Compose with Control.perturbed for each proposed time interval. -/
noncomputable section
namespace Principles.Solar
variable {ι : Type} [DecidableEq ι]

def additional (sun : ι) (μ c : ℝ) (s : ι → State) (i : ι) : Vec :=
  if i = sun then 0 else
    correction μ c ((s i).p-(s sun).p) ((s i).v-(s sun).v)

def allowance (sun : ι) (μ c : ℝ) (d W E V : ι → ℝ) (i : ι) :=
  if i = sun then 0 else uncertainty μ c (d i) (W i) (E i+E sun) (V i+V sun)

private theorem relative_error (a b u v : Vec) {x y : ℝ}
    (h : length (a-u) < x) (g : length (b-v) < y) :
    length (a-b-(u-v)) ≤ x+y := by
  rw [show a-b-(u-v) = a-u-(b-v) by abel]
  exact (triangle ..).trans (add_le_add h.le g.le)

theorem variation_bound (sun : ι) (μ c : ℝ) (mass : 0 ≤ μ) (q : ι → State) (d W E V : ι → ℝ)
    (clear : ∀ i, i ≠ sun → 0 < d i ∧ d i+(E i+E sun) ≤ length ((q i).p-(q sun).p))
    (speed : ∀ i, i ≠ sun → length ((q i).v-(q sun).v)+(V i+V sun) ≤ W i) :
    Control.sensitivity (additional sun μ c) q E V (allowance sun μ c d W E V) := by
  intro p h i
  by_cases same : i = sun
  · simp [same,additional,allowance,length,dot]
  simp only [additional,allowance,if_neg same]
  have dp := relative_error _ _ _ _ (h i).1 (h sun).1
  have dv := relative_error _ _ _ _ (h i).2 (h sun).2
  obtain ⟨hd,hq⟩ := clear i same
  have hv := speed i same
  have position := (abs_le.mp (reverse_triangle ((p i).p-(p sun).p) ((q i).p-(q sun).p))).1
  have velocity := (abs_le.mp (reverse_triangle ((p i).v-(p sun).v) ((q i).v-(q sun).v))).2
  have nn (a : Vec) : 0 ≤ length a := Real.sqrt_nonneg _
  exact difference _ _ _ _ _ _ _ _ _ _ mass hd (by linarith)
    (by linarith [nn ((p i).p-(p sun).p-((q i).p-(q sun).p))]) (by linarith)
    (by linarith [nn ((p i).v-(p sun).v-((q i).v-(q sun).v))]) dp dv

end Principles.Solar
