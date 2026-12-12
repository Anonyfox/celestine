import Principles.AverageChord
import Principles.Revolutions

/-! A true integer-turn shortcut. Mean motion at the start defines
    the duration. Return the initial state directly if both certified
    output errors are acceptable. No phase solve is needed. -/
noncomputable section
namespace Principles.Revolution
open Real Set Orbit Transport

@[local simp] private theorem sine_turn (k : ℤ) : sin ((k:ℝ)*(2*π)) = 0 := by
  simpa only [zero_add,sin_zero] using sin_add_int_mul_two_pi 0 k

theorem nominal {s : State} {μ t : ℝ} (h : s.Bound μ) {k : ℤ}
    (eq : mean μ s*t = k*(2*π)) :
    h.shape.phase (mean μ s*t) = k*(2*π) ∧ h.atDay t = s ∧ distance h t = R μ s := by
  have turn : h.shape.phase (mean μ s*t) = k*(2*π) := by
    rw [eq,← zero_add ((k:ℝ)*(2*π)),Ellipse.shift,Ellipse.epoch,zero_add]
  refine ⟨turn,?_,?_⟩
  · have ret : h.atDay t = h.atDay 0 := by
      simp only [State.Bound.atDay,← (match_clock h).1,turn,mul_zero,Ellipse.epoch,
        Ellipse.coordinate,Ellipse.speed,Ellipse.tangent,Ellipse.f,Ellipse.g,Ellipse.df,
        Ellipse.dg,Ellipse.radius,sine_turn,cos_int_mul_two_pi,sin_zero,cos_zero]
    exact ret.trans h.initial
  · rw [distance,turn,(match_clock h).2.1]
    simp [Ellipse.radius]

/-- Local inverse at any integer turn. Recover the actual radius at
    the epoch in place of the worst radius anywhere on the ellipse. -/
theorem inverse_turn (o : Ellipse) (k : ℤ) (x : ℝ) :
    (o.x-o.e/2*|x-k*(2*π)|)*|x-k*(2*π)| ≤ |o.clock x-k*(2*π)| := by
  let a := (k:ℝ)*(2*π)
  have ha : o.radius a = o.x := by simp [a,Ellipse.radius]
  have hc : o.clock a = a := by simp [a,Ellipse.clock]
  have le := affine (a := a) (b := x) (F := fun u => o.clock u-o.x*u)
    (K := 0) (L := o.e) (R := 0) fun t _ => by
      have z := estimate (a := a) (b := t) (F := o.radius) (B := o.e) fun u _ =>
        ⟨_,o.radius_rate u,o.radial_bound u⟩
      rw [ha] at z
      refine ⟨_,(o.clock_rate t).sub ((hasDerivAt_id' t).const_mul o.x),by simpa using z⟩
  dsimp only at le
  rw [hc] at le
  have tri := abs_sub (o.clock x-a) (o.clock x-o.x*x-(a-o.x*a))
  rw [show o.clock x-a-(o.clock x-o.x*x-(a-o.x*a))=o.x*(x-a) by ring,
    abs_mul,abs_of_pos o.initial] at tri
  change (o.x-o.e/2*|x-a|)*|x-a| ≤ |o.clock x-a|
  rw [sub_mul,mul_assoc (o.e/2),← sq,sq_abs]
  linarith

def turnPhase (t K L D C S J : ℝ) :=
  ((K+S*D)*|t| +L/2*t^2)/(J-S*C)

variable {a b μ C D K L : ℝ} {s : ℝ → State} {f : ℝ → Vec} {r : Rates} {θ : ℝ → ℝ}
    (h : Arc μ s f a b) (bound : ∀ t ∈ uIcc a b, r.Covers μ (s t) (f t))
    (rate : ∀ t ∈ uIcc a b, HasDerivAt θ (omega μ (s t)) t)
    (cn : 0 ≤ C) (dn : 0 ≤ D)
    (ok : ∀ t ∈ uIcc a b, Support C D (omega μ (s t)))
    {k : ℤ} (eq : mean μ (s a)*(b-a) = k*(2*π))
private theorem sine (u : ℝ) (n : ℤ) : |sin u| ≤ |u-n*(2*π)| := by
  have h := estimate (a := (n:ℝ)*(2*π)) (b := u) (F := sin) (B := 1)
    fun t _ => ⟨_,hasDerivAt_sin t,abs_cos_le_one t⟩
  simpa using h

include h bound rate cn dn ok eq
theorem clock_turn (kn : 0 ≤ K) (ln : 0 ≤ L)
    (meanBound : ∀ t ∈ uIcc a b, |mean μ (s t)-mean μ (s a)| ≤ K+L*|t-a|)
    {J : ℝ} (slope : J*|θ b-θ a-k*(2*π)| ≤ |h.start.shape.clock (θ b-θ a)-k*(2*π)|)
    (pos : 0 < J-r.shape*C) :
    |θ b-θ a-k*(2*π)| ≤ turnPhase (b-a) K L D C r.shape J := by
  let n := mean μ (s a)
  have e := average (a := a) (b := b) (p := fun t => X μ (s t)) (q := fun t => Y μ (s t))
      (z := fun t => θ t-n*t) (θ := θ) r.shape0 cn dn kn ln fun t ht => by
    have d := h t ht
    refine ⟨_,_,_,mean μ (s t)-n,rate t ht,d.shape_rates.1,d.shape_rates.2,?_,
      ok t ht,(bound t ht).shape,meanBound t ht⟩
    convert (rate t ht).sub ((hasDerivAt_id' t).const_mul n) using 1
    linarith [d.clock_rate.2]
  have z := slope
  have arg : h.start.shape.clock (θ b-θ a)-mean μ (s a)*(b-a) =
      θ b-n*b-(θ a-n*a)+Y μ (s a)-right (X μ (s a)) (Y μ (s a)) (θ b-θ a) := by
    rw [Ellipse.clock_form]
    unfold Ellipse.radial right X n
    rw [(match_clock h.start).2.1,(match_clock h.start).2.2]; ring
  rw [eq] at arg
  rw [arg] at z
  unfold turnPhase
  rw [le_div_iff₀ pos]
  linarith [z.trans e,mul_le_mul_of_nonneg_left (sine (θ b-θ a) k) (mul_nonneg r.shape0 cn)]

omit eq in
theorem position_turn {P : ℝ} (angle : |θ b-θ a-k*(2*π)| ≤ P) (i : Fin 3) :
    |(s b).p i-(s a).p i| ≤ r.length*(D*|b-a| +C*P)+(s a).axis μ*P := by
  have e := average (a := a) (b := b) (p := fun t => A μ (s t) i) (q := fun t => B μ (s t) i)
      (z := fun t => (s t).p i) (θ := θ) (K := 0) (L := 0) r.length0 cn dn le_rfl le_rfl
      fun t ht => by
    obtain ⟨x,y,z⟩ := (h t ht).length_rates i
    exact ⟨_,_,_,0,rate t ht,x,y,by simpa using z,ok t ht,(bound t ht).length i,by simp⟩
  simp only [zero_mul,zero_div,zero_add] at e
  have v := (Transport.change (units_bound h.start i).1 h.start.major.le (θ b-θ a)
    (↑k*(2*π))).2
  have z : right (A μ (s a) i) (B μ (s a) i) (↑k*(2*π)) = B μ (s a) i := by simp [right]
  rw [z] at v
  have l := mul_le_mul_of_nonneg_left (mul_le_mul_of_nonneg_left
    ((sine (θ b-θ a) k).trans angle) cn) r.length0
  have vel := v.trans (mul_le_mul_of_nonneg_left angle h.start.major.le)
  exact abs_le.mpr ⟨by linarith [(abs_le.mp e).1,(abs_le.mp vel).1],
    by linarith [(abs_le.mp e).2,(abs_le.mp vel).2]⟩

omit cn dn ok in
theorem velocity_turn {P V : ℝ} (angle : |θ b-θ a-k*(2*π)| ≤ P)
    (speed : length (s b).v ≤ V) (i : Fin 3) :
    |(s b).v i-(s a).v i| ≤ (r.speed*|b-a| +σ μ (s a)*P+
      (r.shape*|b-a| +h.start.shape.e*P)*V)/R μ (s a) := by
  obtain ⟨u,ret,rad⟩ := nominal h.start eq
  rw [← u] at angle
  have x := h.weighted_with bound rate angle i
  have y := h.radius_with bound rate angle
  rw [rad,ret] at x
  rw [rad] at y
  exact quotient x y ((coordinate _ i).trans speed)
    ((match_clock h.start).2.1.symm ▸ h.start.shape.initial)

end Principles.Revolution



