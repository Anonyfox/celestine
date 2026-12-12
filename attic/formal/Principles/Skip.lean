import Principles.Arc
import Principles.Chord
import Principles.Scaled

/-! A sufficient certificate for replacing an entire perturbed segment
    by a single Kepler drift. Every envelope is over the whole segment.
    There are no samples, assumed endpoint errors, or limits on turns. -/
noncomputable section
namespace Principles

open Real Set Transport

namespace Transport

theorem sides {p q K : ℝ} (unit : p^2+q^2 ≤ K^2) (pos : 0 ≤ K) (u : ℝ) :
    |left p q u| ≤ K ∧ |right p q u| ≤ K := by
  have e := (norm p q u).le.trans unit
  constructor
  · rw [← sq_le_sq₀ (abs_nonneg _) pos,sq_abs]; linarith [sq_nonneg (right p q u)]
  · rw [← sq_le_sq₀ (abs_nonneg _) pos,sq_abs]; linarith [sq_nonneg (left p q u)]

theorem change {p q K : ℝ} (unit : p^2+q^2 ≤ K^2) (pos : 0 ≤ K) (u v : ℝ) :
    |left p q u-left p q v| ≤ K*|u-v| ∧ |right p q u-right p q v| ≤ K*|u-v| := by
  constructor <;> apply estimate <;> intro t _
  · refine ⟨-right p q t,?_,by rw [abs_neg]; exact (sides unit pos t).2⟩
    convert ((hasDerivAt_cos t).const_mul p).sub ((hasDerivAt_sin t).const_mul q) using 1
    unfold right; ring
  · refine ⟨left p q t,?_,(sides unit pos t).1⟩
    convert ((hasDerivAt_sin t).const_mul p).add ((hasDerivAt_cos t).const_mul q) using 1
    unfold left; ring

end Transport

namespace Orbit

theorem units_bound {μ : ℝ} {s : State} (h : s.Bound μ) (i : Fin 3) :
    A μ s i^2+B μ s i^2 ≤ s.axis μ^2 ∧ C μ s i^2+D μ s i^2 ≤ σ μ s^2 := by
  unfold A B C D
  rw [units h,mul_pow,mul_pow,mul_pow,mul_pow,← mul_add,← mul_add]
  constructor <;> exact mul_le_of_le_one_right (sq_nonneg _) (row i h)

structure Rates where
  turn : ℝ
  work : ℝ
  shape : ℝ
  length : ℝ
  speed : ℝ
  turn0 : 0 ≤ turn
  shape0 : 0 ≤ shape
  length0 : 0 ≤ length
  speed0 : 0 ≤ speed

namespace Rates
variable (r : Rates)

structure Covers (μ : ℝ) (s : State) (f : Vec) : Prop where
  turn : |omega μ s| ≤ r.turn
  work : |-3*k μ s f*mean μ s| ≤ r.work
  shape : dx μ s f^2+dy μ s f^2 ≤ r.shape^2
  length : ∀ i, dA μ s f i^2+dB μ s f i^2 ≤ r.length^2
  speed : ∀ i, dC μ s f i^2+dD μ s f i^2 ≤ r.speed^2

def chord (t : ℝ) := min (2*|t|) (r.turn/2*t^2)
def phase (e t : ℝ) := (r.work/2*t^2+r.shape*r.chord t)/(1-e)
def radius (e t : ℝ) := r.shape*|t|+e*r.phase e t
def location (e t axis : ℝ) := r.length*r.chord t+axis*r.phase e t
def velocity (e t scale distance speed : ℝ) :=
  (r.speed*|t|+scale*r.phase e t+r.radius e t*|speed|)/(distance-r.radius e t)
end Rates

namespace Arc
variable {μ a b : ℝ} {s : ℝ → State} {f : ℝ → Vec} (h : Arc μ s f a b)
  {r : Rates} (bound : ∀ t ∈ uIcc a b, r.Covers μ (s t) (f t))
  {θ : ℝ → ℝ} (rate : ∀ t ∈ uIcc a b, HasDerivAt θ (omega μ (s t)) t)
include h bound rate

theorem phase :
    |θ b-θ a-h.start.shape.phase (mean μ (s a)*(b-a))| ≤ r.phase h.start.shape.e (b-a) := by
  apply (h.start.shape.residual _ _).trans
  apply div_le_div_of_nonneg_right _ (sub_pos.mpr h.start.shape.bound).le
  let n := mean μ (s a)
  have e := shifted (a := a) (b := b) (p := fun t => X μ (s t)) (q := fun t => Y μ (s t))
      (c := fun t => θ t-n*t) (θ := θ) (L := r.work) r.shape0 r.turn0 fun t ht => by
    have d := h t ht
    have c := bound t ht
    refine ⟨_,_,_,mean μ (s t)-n,rate t ht,d.shape_rates.1,d.shape_rates.2,?_,
      c.turn,c.shape,?_⟩
    · convert (rate t ht).sub ((hasDerivAt_id' t).const_mul n) using 1
      linarith [d.clock_rate.2]
    · apply estimate (F := fun u => mean μ (s u))
      intro u hu
      have sub := uIcc_subset_uIcc left_mem_uIcc ht hu
      exact ⟨_,(h u sub).mean_rate,(bound u sub).work⟩
  convert e using 2
  rw [Ellipse.clock_form]
  unfold Ellipse.radial right X n
  dsimp only
  rw [(match_clock h.start).2.1,(match_clock h.start).2.2]
  ring

theorem location_with {P : ℝ}
    (phaseBound : |θ b-θ a-h.start.shape.phase (mean μ (s a)*(b-a))| ≤ P) (i : Fin 3) :
    |(s b).p i-(h.start.atDay (b-a)).p i| ≤
      r.length*r.chord (b-a)+(s a).axis μ*P := by
  have e := shifted (a := a) (b := b) (p := fun t => A μ (s t) i) (q := fun t => B μ (s t) i)
      (c := fun t => (s t).p i) (θ := θ) (L := 0) r.length0 r.turn0 fun t ht => by
    obtain ⟨x,y,z⟩ := (h t ht).length_rates i
    have c := bound t ht
    exact ⟨_,_,_,0,rate t ht,x,y,by simpa using z,c.turn,c.length i,by simp⟩
  have p := phaseBound
  dsimp only at e
  rw [(prediction i h.start (b-a)).1]
  unfold position
  rw [(at_start i h.start).1] at e
  have v := (change (units_bound h.start i).1 h.start.major.le (θ b-θ a)
    (h.start.shape.phase (mean μ (s a)*(b-a)))).2
  apply (abs_sub_le _ (right (A μ (s a) i) (B μ (s a) i) (θ b-θ a)-J μ (s a) i) _).trans
  apply add_le_add
  · unfold Rates.chord; convert e using 1 <;> ring_nf
  · rw [sub_sub_sub_cancel_right]
    exact v.trans (mul_le_mul_of_nonneg_left p h.start.major.le)

theorem location (i : Fin 3) :
    |(s b).p i-(h.start.atDay (b-a)).p i| ≤
      r.location h.start.shape.e (b-a) ((s a).axis μ) :=
  h.location_with bound rate (h.phase bound rate) i

end Arc
end Orbit
end Principles
