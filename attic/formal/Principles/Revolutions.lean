import Principles.Exchange

/-! A revolution is a property of the reference ellipse. The clock
    of the moving system accumulates an explicitly bounded defect.
    All rates use days and radians, positions AU and velocities AU/day. -/
noncomputable section
namespace Principles.Revolution
open Real Set Orbit

theorem frozen {μ a b m : ℝ} {s : ℝ → State} {q : Vec}
    (arc : Arc μ s (fun t => tide m (s t).p q) a b)
    (rp : 0 < length q) (sep : ∀ t ∈ uIcc a b, 0 < length ((s t).p-q))
    (closed : (s b).p = (s a).p) : σ μ (s b) = σ μ (s a) := by
  have bound := arc.return_energy (U := fun t => potential m (s t).p q) (B := 0)
    (fun t ht => by
      have der := power (p := fun t => (s t).p) (q := fun _ => q) (w := 0) m
        (arc t ht).position (fun i => hasDerivAt_const _ _) rp (sep t ht)
      exact ⟨_,der,by simp [change,gradient,dot]⟩) (by simp only [closed])
  simp only [mul_zero,zero_mul,abs_nonpos_iff,sub_eq_zero] at bound
  exact (sq_eq_sq₀ (positive arc.finish).le (positive arc.start).le).mp bound

theorem coordinate (p : Vec) (i : Fin 3) : |p i| ≤ length p := by
  rw [← sq_le_sq₀ (abs_nonneg _) (show 0 ≤ length _ from sqrt_nonneg _),sq_abs,length_sq]
  exact component i p

/-- Use the true speed bound in the radius discrepancy. This removes
    a second division guard even if the radius error is large. -/
theorem quotient {x y u v P Q V : ℝ} (close : |x*u-y*v| ≤ P)
    (rad : |x-y| ≤ Q) (speed : |u| ≤ V) (pos : 0 < y) :
    |u-v| ≤ (P+Q*V)/y := by
  rw [le_div_iff₀ pos,← abs_of_pos pos,← abs_mul,
    show (u-v)*y=x*u-y*v-(x-y)*u by ring]
  apply (abs_sub ..).trans
  rw [abs_mul]
  exact add_le_add close (mul_le_mul rad speed (abs_nonneg _) ((abs_nonneg _).trans rad))

variable {ι : Type} [Fintype ι] [DecidableEq ι] {M a b H : ℝ} {m : ι → ℝ}
    {s : ℝ → ι → State} {c : ι → Band} {d : ι → ι → ℝ}

def allowance (μ S W B e t : ℝ) (r : Rates) :=
  min (r.phase e t) (((3*S/μ*W+2*r.shape)*|t|+3*S/μ*B/2*t^2)/(1-e))

def budget (i : ι) (test : Test M m (s a) H c d) (t : ℝ) :=
  let h := (test.fit i).start
  allowance (M+m i) (c i).w.hi (spread m c d i) (movement m c d i)
    h.shape.e t ((c i).w.rates h.mass)

variable (sys : System M m s a b) (test : Test M m (s a) H c d) (size : |b-a| ≤ H)
include sys test size

theorem anomaly (i : ι) {θ : ℝ → ℝ}
    (rate : ∀ t ∈ uIcc a b, HasDerivAt θ (omega (M+m i) (s t i)) t) :
    |θ b-θ a-(test.fit i).start.shape.phase (mean (M+m i) (s a i)*(b-a))| ≤ budget i test (b-a) := by
  have h := orbit sys test size i
  have bound := h.envelope ((test.fit i).sub size) (forces sys test size i)
  exact le_min (h.phase bound rate) (h.averaged_phase (exchange sys test size i)
    (fun _ ht => (state sys test size ht i).2.2) (oscillation sys test size i) bound rate)

theorem turns (i : ι) (k : ℤ) (nominal : mean (M+m i) (s a i)*(b-a) = k*(2*π))
    {θ : ℝ → ℝ} (rate : ∀ t ∈ uIcc a b, HasDerivAt θ (omega (M+m i) (s t i)) t) :
    |θ b-θ a-k*(2*π)| ≤ budget i test (b-a) := by
  have r := anomaly sys test size i rate
  rw [nominal,← zero_add ((k:ℝ)*(2*π)),Ellipse.shift,Ellipse.epoch,zero_add] at r
  exact r

theorem skip (i : ι) (ecc : (test.fit i).start.shape.e ≤ 1/2) (j : Fin 3) :
    let h := (test.fit i).start
    let r := (c i).w.rates h.mass
    let P := budget i test (b-a)+tolerance
    let q := drift h (b-a)
    |(s b i).p j-q.p j| ≤ r.length*r.chord (b-a)+(s a i).axis (M+m i)*P ∧
    |(s b i).v j-q.v j| ≤ (r.speed*|b-a|+σ (M+m i) (s a i)*P+
      (r.shape*|b-a|+h.shape.e*P)*(c i).speed)/driftRadius h (b-a) := by
  intro h r P q
  have arc := orbit sys test size i
  obtain ⟨θ,rate⟩ := arc.primitive
  have bound := arc.envelope ((test.fit i).sub size) (forces sys test size i)
  have phase := anomaly sys test size i rate
  have join {p q r x y : ℝ} (l : |p-q| ≤ x) (m : |r-q| ≤ y) : |p-r| ≤ x+y :=
    (abs_sub_le _ q _).trans (add_le_add l ((abs_sub_comm q r).le.trans m))
  obtain ⟨loc,vel⟩ := drift_error h ecc (b-a) j
  obtain ⟨rad,pos⟩ := drift_range h ecc (b-a)
  unfold P
  constructor
  · rw [mul_add,← add_assoc]
    exact join (arc.location_with bound rate phase j) loc
  · apply quotient (x := R (M+m i) (s b i)) _ _ ((coordinate _ j).trans (state sys test size right_mem_uIcc i).2.1) pos
    · rw [mul_add,← add_assoc]
      exact join (arc.weighted_with bound rate phase j) vel
    · rw [mul_add,← add_assoc]
      exact join (arc.radius_with bound rate phase) rad

end Principles.Revolution

