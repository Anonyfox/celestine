import Principles.Skip

/-! A posteriori test for returning a drift instead of substepping.
    Position in AU, velocity in AU/day. All inputs to the right-hand
    sides come from the initial state, the drift, and segment envelopes. -/
noncomputable section
namespace Principles.Orbit
open Set Transport

theorem ratio {x y u v P Q : ℝ} (close : |x*u-y*v| ≤ P)
    (rad : |x-y| ≤ Q) (safe : Q < y) : |u-v| ≤ (P+Q*|v|)/(y-Q) := by
  have a : y-Q ≤ x := by linarith [(abs_le.mp rad).1]
  rw [le_div_iff₀ (sub_pos.mpr safe),mul_comm]
  apply (mul_le_mul_of_nonneg_right a (abs_nonneg _)).trans
  rw [← abs_of_pos ((sub_pos.mpr safe).trans_le a),← abs_mul,
    show x*(u-v) = x*u-y*v-(x-y)*v by ring]
  apply (abs_sub ..).trans
  rw [abs_mul]
  exact add_le_add close (mul_le_mul_of_nonneg_right rad (abs_nonneg _))

/-- The denominator test uses the *computed* distance. A close
    periapsis elsewhere in the ellipse need not spoil it. -/
def distance {s : State} {μ : ℝ} (h : s.Bound μ) (t : ℝ) :=
  h.shape.radius (h.shape.phase (mean μ s*t))

namespace Arc
variable {μ a b : ℝ} {s : ℝ → State} {f : ℝ → Vec} (h : Arc μ s f a b)
  {r : Rates} (bound : ∀ t ∈ uIcc a b, r.Covers μ (s t) (f t))
  {θ : ℝ → ℝ} (rate : ∀ t ∈ uIcc a b, HasDerivAt θ (omega μ (s t)) t)
include h bound rate

theorem radius_with {P : ℝ}
    (phaseBound : |θ b-θ a-h.start.shape.phase (mean μ (s a)*(b-a))| ≤ P) :
    |R μ (s b)-distance h.start (b-a)| ≤ r.shape*|b-a|+h.start.shape.e*P := by
  let u := θ b-θ a
  let v := h.start.shape.phase (mean μ (s a)*(b-a))
  let l := left (X μ (s a)) (Y μ (s a))
  have eq : h.start.shape.radius v = 1-l v := by
    unfold l left X Ellipse.radius
    rw [(match_clock h.start).2.1,(match_clock h.start).2.2]; ring
  have sh := h.shape rate r.shape0 (fun t ht => (bound t ht).shape)
  have rhs := r.shape0
  have x := (sides sh (by positivity) 0).1
  simp only [left,Real.cos_zero,Real.sin_zero,mul_one,mul_zero,sub_zero] at x
  have d := (change (shape_norm h.start).le h.start.shape.nonneg u v).1
  have e := d.trans (mul_le_mul_of_nonneg_left phaseBound h.start.shape.nonneg)
  change |R μ (s b)-h.start.shape.radius v| ≤ _
  rw [eq,show R μ (s b)-(1-l v) = -(X μ (s b)-l v) by unfold X; ring,abs_neg]
  exact (abs_sub_le _ (l u) _).trans (add_le_add x e)

theorem radius :
    |R μ (s b)-distance h.start (b-a)| ≤ r.radius h.start.shape.e (b-a) :=
  h.radius_with bound rate (h.phase bound rate)

theorem weighted_with {P : ℝ}
    (phaseBound : |θ b-θ a-h.start.shape.phase (mean μ (s a)*(b-a))| ≤ P) (i : Fin 3) :
    |R μ (s b)*(s b).v i-distance h.start (b-a)*(h.start.atDay (b-a)).v i| ≤
      r.speed*|b-a|+σ μ (s a)*P := by
  let u := θ b-θ a
  let v := h.start.shape.phase (mean μ (s a)*(b-a))
  have turn := rotate (p := fun t => C μ (s t) i) (q := fun t => D μ (s t) i)
      (θ := θ) (a := a) (b := b) r.speed0 fun t ht => by
    obtain ⟨x,y⟩ := (h t ht).velocity_rates i
    exact ⟨_,_,_,rate t ht,x,y,(bound t ht).speed i⟩
  have rs := r.speed0
  have x := (sides turn (by positivity) 0).1
  simp only [left,Real.cos_zero,Real.sin_zero,mul_one,mul_zero,sub_zero] at x
  have d := (change (units_bound h.start i).2 (positive h.start).le u v).1
  have e := d.trans (mul_le_mul_of_nonneg_left phaseBound (positive h.start).le)
  rw [(at_start i h.finish).2,(prediction i h.start (b-a)).2]
  unfold distance
  rw [mul_div_cancel₀ _ (h.start.shape.positive _).ne']
  exact (abs_sub_le _ (momentum μ (s a) i u) _).trans (add_le_add x e)

theorem weighted (i : Fin 3) :
    |R μ (s b)*(s b).v i-distance h.start (b-a)*(h.start.atDay (b-a)).v i| ≤
      r.speed*|b-a|+σ μ (s a)*r.phase h.start.shape.e (b-a) :=
  h.weighted_with bound rate (h.phase bound rate) i

theorem speed (i : Fin 3)
    (safe : r.radius h.start.shape.e (b-a) < distance h.start (b-a)) :
    |(s b).v i-(h.start.atDay (b-a)).v i| ≤
      r.velocity h.start.shape.e (b-a) (σ μ (s a)) (distance h.start (b-a))
        ((h.start.atDay (b-a)).v i) := by
  exact ratio (h.weighted bound rate i) (h.radius bound rate) safe

omit rate in
theorem skip (safe : r.radius h.start.shape.e (b-a) < distance h.start (b-a)) (i : Fin 3) :
    let predicted := h.start.atDay (b-a)
    let e := h.start.shape.e
    |(s b).p i-predicted.p i| ≤ r.location e (b-a) ((s a).axis μ) ∧
    |(s b).v i-predicted.v i| ≤
      r.velocity e (b-a) (σ μ (s a)) (distance h.start (b-a)) (predicted.v i) := by
  obtain ⟨_,d⟩ := h.primitive
  exact ⟨h.location bound d i,h.speed bound d i safe⟩

end Arc
end Principles.Orbit
