import Principles.Envelope

/-! Composition and a lossless limiting case. No uniqueness theorem
    about planetary motion and no prior choice of anomaly is assumed. -/
noncomputable section
namespace Principles.Orbit.Arc
open Real Set

variable {μ a b : ℝ} {s : ℝ → State} {f : ℝ → Vec} (h : Arc μ s f a b)
include h

theorem certificate {w : Envelope} (fit : w.Fits h.start (b-a))
    (force : ∀ t ∈ uIcc a b, length (f t) ≤ w.F)
    (safe : (w.rates h.start.mass).radius h.start.shape.e (b-a) < distance h.start (b-a)) :
    let r := w.rates h.start.mass
    let predicted := h.start.atDay (b-a)
    let e := h.start.shape.e
    ∀ i, |(s b).p i-predicted.p i| ≤ r.location e (b-a) ((s a).axis μ) ∧
      |(s b).v i-predicted.v i| ≤
        r.velocity e (b-a) (σ μ (s a)) (distance h.start (b-a)) (predicted.v i) :=
  h.skip (h.envelope fit force) safe

theorem exact_drift (free : ∀ t ∈ uIcc a b, f t = 0) : s b = h.start.atDay (b-a) := by
  let E := (1+h.start.shape.e)/2
  have high : E < 1 := by unfold E; linarith [h.start.shape.bound]
  have low : h.start.shape.e < E := by unfold E; linarith [h.start.shape.bound]
  have pos := sub_pos.mpr high
  let w : Envelope := ⟨0,E,√((1+E)/(1-E)),σ μ (s a),σ μ (s a),le_rfl,high,
    sqrt_nonneg _,by
      rw [sq_sqrt (div_nonneg (by linarith [h.start.shape.nonneg]) pos.le),
        div_mul_cancel₀ _ pos.ne'],positive h.start,positive h.start⟩
  have fit : w.Fits h.start (b-a) := by
    constructor <;> simp [w,Envelope.U,low]
  have force : ∀ t ∈ uIcc a b, length (f t) ≤ w.F := by
    intro t ht; simp [w,free t ht,length,dot]
  have safe : (w.rates h.start.mass).radius h.start.shape.e (b-a) < distance h.start (b-a) := by
    simp [w,Envelope.rates,Envelope.K,Envelope.U,Rates.radius,Rates.phase]
    exact h.start.shape.positive _
  have both := h.certificate fit force safe
  simp [w,Envelope.rates,Envelope.T,Envelope.K,Envelope.U,Rates.location,Rates.velocity,
    Rates.radius,Rates.phase,sub_eq_zero] at both
  exact congrArg₂ State.mk (funext fun i => (both i).1) (funext fun i => (both i).2)

end Principles.Orbit.Arc
