import Principles.DriftTest
import Principles.Readout
import Principles.Horner

/-! Composition without reference to the unknown trajectory on the
    right-hand side. All formulas are over ℝ, including the reduction.
    The initial angular bound applies only to the initial ellipse. -/
noncomputable section
namespace Principles.Orbit
open Set Transport

namespace Rates
variable (r : Rates)

def angular (e t : ℝ) := r.phase e t+tolerance
def radialError (e t : ℝ) := r.shape*|t|+e*r.angular e t
def positionError (e t axis : ℝ) := r.length*r.chord t+axis*r.angular e t
def speedError (e t scale distance speed : ℝ) :=
  (r.speed*|t|+scale*r.angular e t+r.radialError e t*|speed|)/(distance-r.radialError e t)

end Rates

private theorem join {p q r x y : ℝ} (a : |p-q| ≤ x) (b : |r-q| ≤ y) :
    |p-r| ≤ x+y := (abs_sub_le _ q _).trans (add_le_add a ((abs_sub_comm q r).le.trans b))

namespace Arc
variable {μ a b : ℝ} {s : ℝ → State} {f : ℝ → Vec} (h : Arc μ s f a b)
include h

/-- Enough for returning a drift without propagating substeps. Accept
    only if the resulting errors fit the caller's separate budgets. -/
theorem certified_drift {w : Envelope} (fit : w.Fits h.start (b-a))
    (force : ∀ t ∈ uIcc a b, length (f t) ≤ w.F) (ecc : h.start.shape.e ≤ 1/2)
    (safe : (w.rates h.start.mass).radialError h.start.shape.e (b-a) < driftRadius h.start (b-a)) :
    let r := w.rates h.start.mass
    let approx := drift h.start (b-a)
    let e := h.start.shape.e
    ∀ i, |(s b).p i-approx.p i| ≤ r.positionError e (b-a) ((s a).axis μ) ∧
      |(s b).v i-approx.v i| ≤
        r.speedError e (b-a) (σ μ (s a)) (driftRadius h.start (b-a)) (approx.v i) := by
  intro r body e i
  obtain ⟨_,d⟩ := h.primitive
  have covers := h.envelope fit force
  obtain ⟨loc,vel⟩ := drift_error h.start ecc (b-a) i
  have rad : |R μ (s b)-driftRadius h.start (b-a)| ≤ r.radialError e (b-a) := by
    apply (join (h.radius covers d) (drift_range h.start ecc (b-a)).1).trans
    change r.radius e _+e*tolerance ≤ _
    unfold Rates.radialError Rates.radius Rates.angular
    exact le_of_eq (by ring)
  constructor
  · apply (join (h.location covers d i) loc).trans
    change r.location e _ _+_ ≤ _
    unfold Rates.location Rates.positionError Rates.angular
    exact le_of_eq (by ring)
  · apply ratio _ rad safe
    apply (join (h.weighted covers d i) vel).trans
    change r.speed*|b-a|+σ μ (s a)*r.phase e _+_ ≤ _
    unfold Rates.angular
    exact le_of_eq (by ring)

end Arc
end Principles.Orbit
