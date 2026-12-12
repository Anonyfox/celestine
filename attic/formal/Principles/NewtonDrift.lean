import Principles.Continuation
import Principles.Clearance

/-! A finite Newtonian system. The only premise about the unknown
    trajectory is that it solves the specified noncollision equations.
    The acceptance tests involve the epoch state and the requested time. -/
noncomputable section
namespace Principles.Tide
open Set Orbit
variable {ι : Type} [Fintype ι] [DecidableEq ι]

def relativeState (q : ι → State) (i j : ι) : State :=
  ⟨(q i).p-(q j).p,(q i).v-(q j).v⟩

theorem newton_drift {μ B : ι → ℝ} {a b : ℝ} {s : ℝ → ι → State}
    (sys : ∀ t ∈ uIcc a b, dynamics μ s t)
    (i j : ι) (dif : i ≠ j) (clear : Clear μ (s a) B (b-a))
    (initial : (relativeState (s a) i j).Bound (μ j+μ i))
    {w : Envelope} (fit : w.Fits initial (b-a)) (force : perturbing μ (s a) B i j ≤ w.F)
    (ecc : initial.shape.e ≤ 1/2)
    (safe : (w.rates initial.mass).radialError initial.shape.e (b-a) < driftRadius initial (b-a)) :
    let r := w.rates initial.mass
    let approx := drift initial (b-a)
    let e := initial.shape.e
    let p := relativeState (s a) i j
    let q := relativeState (s b) i j
    ∀ k, |q.p k-approx.p k| ≤ r.positionError e (b-a) (p.axis (μ j+μ i)) ∧
      |q.v k-approx.v k| ≤
        r.speedError e (b-a) (σ (μ j+μ i) p) (driftRadius initial (b-a)) (approx.v k) := by
  let p := fun t => relativeState (s t) i j
  let f := fun t => tides μ (fun l => (s t l).p) i j
  have limit : ∀ t ∈ uIcc a b, length (f t) ≤ w.F :=
    fun t ht => (force_limit clear sys i j t ht).trans force
  have sep : ∀ t ∈ uIcc a b, 0 < length (p t).p := fun t ht => (sys t ht).1 i j dif
  have cont : ContinuousOn (fun t => margin (μ j+μ i) w.E (p t)) (uIcc a b) := by
    intro t ht
    have d := (sys t ht).2
    exact (margin_continuous (s := p)
      (fun l => ((d i l).1.sub (d j l).1).continuousAt)
      (fun l => ((d i l).2.sub (d j l).2).continuousAt) (sep t ht)).continuousWithinAt
  have arc : Arc (μ j+μ i) p f a b :=
    continue_arc initial fit sep cont (fun t ht => from_system (sys t ht) i j dif) limit
  exact arc.certified_drift fit limit ecc safe

end Principles.Tide
