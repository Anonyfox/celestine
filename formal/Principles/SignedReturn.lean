import Principles.WholeTurns

/-! Signed cancellation test, in AU and AU/TDB day. A nominal Kepler
    period need not be a period of the actual oscillator. Keep the
    endpoint phase separate from the integrated disturbing forces.
    All integrals are oriented, including backwards propagation. -/
noncomputable section
namespace Principles.Revolution.Return
open Real Set Orbit Transport
set_option maxHeartbeats 900000

def positionRate (μ : ℝ) (s : State) (f : Vec) (i : Fin 3) (u : ℝ) :=
  sin u * dA μ s f i + (cos u - 1) * dB μ s f i

def velocityRate (μ : ℝ) (s : State) (f : Vec) (i : Fin 3) (v u : ℝ) :=
  left (dC μ s f i + v * dx μ s f) (dD μ s f i + v * dy μ s f) u

def rotatedPosition (μ : ℝ) (s : State) (i : Fin 3) (u : ℝ) :=
  s.p i + right (A μ s i) (B μ s i) u - B μ s i

def rotatedVelocity (μ : ℝ) (s : State) (i : Fin 3) (v u : ℝ) :=
  left (C μ s i) (D μ s i) u + v * (left (X μ s) (Y μ s) u - 1)

variable {μ t : ℝ} {s : ℝ → State} {f : ℝ → Vec} {θ : ℝ → ℝ}
    (m : Motion μ s (f t) t) (w : HasDerivAt θ (omega μ (s t)) t)

include m w in
theorem derivatives (i : Fin 3) (v β : ℝ) :
    HasDerivAt (fun x => rotatedPosition μ (s x) i (β-θ x)) (positionRate μ (s t) (f t) i (β-θ t)) t ∧
    HasDerivAt (fun x => rotatedVelocity μ (s x) i v (β-θ x)) (velocityRate μ (s t) (f t) i v (β-θ t)) t := by
  obtain ⟨a,b,p⟩ := m.length_rates i
  obtain ⟨c,d⟩ := m.velocity_rates i
  obtain ⟨x,y⟩ := m.shape_rates
  have ang := w.const_sub β
  constructor
  · convert (p.add ((a.mul ang.sin).add (b.mul ang.cos))).sub b using 1
    unfold positionRate; ring
  · convert ((c.mul ang.cos).sub (d.mul ang.sin)).add
      ((((x.mul ang.cos).sub (y.mul ang.sin)).sub_const 1).const_mul v) using 1
    unfold velocityRate left; ring

include m w in
theorem regular (i : Fin 3) (v β : ℝ) (hf : ∀ j, ContinuousAt (fun x => f x j) t) :
    ContinuousAt (fun x => positionRate μ (s x) (f x) i (β-θ x)) t ∧
    ContinuousAt (fun x => velocityRate μ (s x) (f x) i v (β-θ x)) t := by
  have cp (j) := (m.position j).continuousAt
  have cv (j) := (m.velocity j).continuousAt
  have ct := w.continuousAt
  have cr := m.radius.continuousAt
  have cs := m.scale_rate.continuousAt
  have pos := (positive m.bound).ne'
  have rad := m.bound.separated.ne'
  have nn := pow_ne_zero 2 pos
  have cvf : ContinuousAt (fun x => dot (s x).v (f x)) t := by
    simp only [dot,Fin.sum_univ_three]; fun_prop
  have cpf : ContinuousAt (fun x => dot (s x).p (f x)) t := by
    simp only [dot,Fin.sum_univ_three]; fun_prop
  have cpv : ContinuousAt (fun x => dot (s x).p (s x).v) t := by
    simp only [dot,Fin.sum_univ_three]; fun_prop
  have ck : ContinuousAt (fun x => k μ (s x) (f x)) t := cvf.div (cs.pow _) nn
  have cz : ContinuousAt (fun x => Z μ (s x) i) t := by unfold Z; fun_prop
  have cw : ContinuousAt (fun x => W μ (s x) i) t := by
    exact ((cp i).div cr rad).sub ((cpv.mul (cv i)).div_const _)
  have cdz : ContinuousAt (fun x => dz μ (s x) (f x) i) t := by unfold dz; fun_prop
  have cdw : ContinuousAt (fun x => dw μ (s x) (f x) i) t := by unfold dw; fun_prop
  have csin := ((w.const_sub β).sin).continuousAt
  have ccos := ((w.const_sub β).cos).continuousAt
  have axis : ContinuousAt (fun x => μ/σ μ (s x)^2) t := continuousAt_const.div (cs.pow _) nn
  constructor
  · unfold positionRate dA dB; fun_prop
  · unfold velocityRate left dC dD dx dy R Y; fun_prop

variable {ι : Type} [Fintype ι] [DecidableEq ι] {M a b : ℝ} {mass : ι → ℝ}
    {q : ℝ → ι → State}

theorem continuous_force (sys : System M mass q a b) (i : ι) (ht : t ∈ uIcc a b) (k : Fin 3) :
    ContinuousAt (fun x => forcing mass (q x) i k) t := by
  have single {p : ℝ → Vec} (cp : ∀ j, ContinuousAt (fun x => p x j) t)
      (hp : 0 < length (p t)) (u : ℝ) : ContinuousAt (fun x => field u (p x) k) t := by
    have r : ContinuousAt (fun x => length (p x)) t := by
      simp only [length,dot,Fin.sum_univ_three]; fun_prop
    exact (continuousAt_const.mul (cp k)).div (r.pow 3) (pow_ne_zero _ hp.ne')
  have cp (i j) := (sys.dp t ht i j).continuousAt
  simp only [forcing,Finset.sum_apply]
  suffices ∀ S : Finset ι, (∀ j ∈ S, j ≠ i) →
      ContinuousAt (fun x => ∑ j ∈ S, tide (mass j) (q x i).p (q x j).p k) t from
    this _ (fun j hj => (Finset.mem_erase.mp hj).1)
  intro S
  induction S using Finset.induction_on with
  | empty => intro; simp only [Finset.sum_empty]; exact continuousAt_const
  | @insert j S ne ih =>
    intro different
    simp only [Finset.sum_insert ne]
    apply ContinuousAt.add _ (ih (fun u hu => different u (Finset.mem_insert_of_mem hu)))
    exact (single (p := fun x => (q x i).p-(q x j).p) (fun u => (cp i u).sub (cp j u))
      (sys.distinct t ht i j (different j (Finset.mem_insert_self ..))) (mass j)).add
      (single (p := fun x => (q x j).p) (cp j) (sys.sep t ht j) (mass j))

def displacement (μ a b : ℝ) (s : ℝ → State) (f : ℝ → Vec) (θ : ℝ → ℝ) (i : Fin 3) :=
  rotatedPosition μ (s a) i (θ b-θ a) - (s a).p i +
    ∫ t in a..b, positionRate μ (s t) (f t) i (θ b-θ t)

def weightedChange (μ a b : ℝ) (s : ℝ → State) (f : ℝ → Vec) (θ : ℝ → ℝ) (i : Fin 3) :=
  rotatedVelocity μ (s a) i ((s a).v i) (θ b-θ a) +
    ∫ t in a..b, velocityRate μ (s t) (f t) i ((s a).v i) (θ b-θ t)

variable (h : Arc μ s f a b) (rate : ∀ t ∈ uIcc a b, HasDerivAt θ (omega μ (s t)) t)
    (cont : ∀ t ∈ uIcc a b, ∀ i, ContinuousAt (fun u => f u i) t)

include h rate cont in
theorem identities (i : Fin 3) :
    displacement μ a b s f θ i = (s b).p i - (s a).p i ∧
    weightedChange μ a b s f θ i = R μ (s b) * ((s b).v i - (s a).v i) := by
  let v := (s a).v i
  have der t ht := derivatives (h t ht) (rate t ht) i v (θ b)
  have reg t ht := regular (h t ht) (rate t ht) i v (θ b) (cont t ht)
  have loc : ContinuousOn (fun t => positionRate μ (s t) (f t) i (θ b-θ t)) (uIcc a b) :=
    fun t ht => (reg t ht).1.continuousWithinAt
  have vel : ContinuousOn (fun t => velocityRate μ (s t) (f t) i v (θ b-θ t)) (uIcc a b) :=
    fun t ht => (reg t ht).2.continuousWithinAt
  have p := intervalIntegral.integral_eq_sub_of_hasDerivAt
    (fun x hx => (der x hx).1) loc.intervalIntegrable
  have z := intervalIntegral.integral_eq_sub_of_hasDerivAt
    (fun x hx => (der x hx).2) vel.intervalIntegrable
  constructor
  · rw [displacement,p,sub_self]
    simp only [rotatedPosition,right,sin_zero,cos_zero]
    ring
  · unfold weightedChange
    unfold v at z
    rw [z,sub_self]
    simp only [rotatedVelocity,left,X,← (at_start i h.finish).2,sin_zero,cos_zero]
    ring

/-- A whole turn of the actual oscillator cancels the phase terms.
    The two signed integrals still have to vanish. -/
theorem complete {k : ℤ} (init : (s a).Bound μ) (turn : θ b-θ a = k*(2*π)) (i : Fin 3) :
    displacement μ a b s f θ i = (∫ t in a..b, positionRate μ (s t) (f t) i (θ b-θ t)) ∧
    weightedChange μ a b s f θ i = (∫ t in a..b, velocityRate μ (s t) (f t) i ((s a).v i) (θ b-θ t)) := by
  have zero : sin ((k:ℝ)*(2*π)) = 0 := by
    simpa only [zero_add,sin_zero] using sin_add_int_mul_two_pi 0 k
  simp only [displacement,weightedChange,rotatedPosition,rotatedVelocity,left,right,X,turn,zero,
    cos_int_mul_two_pi,← (at_start i init).2]
  constructor <;> ring

include h rate cont in
/-- The state returns exactly when the signed projections cancel
    the two phase residuals, regardless of the sign of elapsed time. -/
theorem exact_iff :
    s b = s a ↔ ∀ i, displacement μ a b s f θ i = 0 ∧ weightedChange μ a b s f θ i = 0 := by
  have eq := identities h rate cont
  have rp : 0 < R μ (s b) := (match_clock h.finish).2.1.symm ▸ h.finish.shape.initial
  constructor
  · intro same i
    rw [(eq i).1,(eq i).2,same]; simp
  intro closed
  have p : (s b).p = (s a).p := by
    funext i; exact sub_eq_zero.mp ((eq i).1.symm.trans (closed i).1)
  have v : (s b).v = (s a).v := by
    funext i
    exact sub_eq_zero.mp ((mul_eq_zero.mp ((eq i).2.symm.trans (closed i).2)).resolve_left rp.ne')
  exact congrArg₂ State.mk p v

include h rate cont in
/-- Componentwise test with arbitrary absolute tolerances in AU and
    AU/day. No approximation of the final radius by its initial value. -/
theorem within_iff (i : Fin 3) (P V : ℝ) :
    (|(s b).p i-(s a).p i| ≤ P ∧ |(s b).v i-(s a).v i| ≤ V) ↔
    (|displacement μ a b s f θ i| ≤ P ∧ |weightedChange μ a b s f θ i| ≤ R μ (s b)*V) := by
  obtain ⟨p,v⟩ := identities h rate cont i
  have rp : 0 < R μ (s b) := (match_clock h.finish).2.1.symm ▸ h.finish.shape.initial
  rw [p,v,abs_mul,abs_of_pos rp,mul_le_mul_iff_right₀ rp]

theorem system {H : ℝ} {c : ι → Band} {d : ι → ι → ℝ} (sys : System M mass q a b)
    (test : Test M mass (q a) H c d) (size : |b-a| ≤ H) (i : ι) :
    ∃ θ : ℝ → ℝ, (∀ t ∈ uIcc a b, HasDerivAt θ (omega (M+mass i) (q t i)) t) ∧
      (q b i = q a i ↔ ∀ j,
        displacement (M+mass i) a b (fun t => q t i) (fun t => forcing mass (q t) i) θ j = 0 ∧
        weightedChange (M+mass i) a b (fun t => q t i) (fun t => forcing mass (q t) i) θ j = 0) := by
  have arc := orbit sys test size i
  obtain ⟨θ,r⟩ := arc.primitive
  exact ⟨θ,r,exact_iff arc r (fun _ ht => continuous_force sys i ht)⟩

/-- Remove any constant part of the disturbing rates *per radian*.
    The primitive contains a nonperiodic term -βu. Dropping that term
    would give a false cancellation even at an exact integer turn. -/
def positionCorrection (α β u : ℝ) := α*(1-cos u)+β*(sin u-u)
def velocityCorrection (γ δ u : ℝ) := γ*sin u+δ*(cos u-1)

include h rate in
theorem centered (i : Fin 3) (α β γ δ : ℝ) {P V : ℝ}
    (loc : ∀ t ∈ uIcc a b, let u := θ b-θ t
      |positionRate μ (s t) (f t) i u -
        omega μ (s t)*(α*sin u+β*(cos u-1))| ≤ P)
    (vel : ∀ t ∈ uIcc a b, let u := θ b-θ t
      |velocityRate μ (s t) (f t) i ((s a).v i) u -
        omega μ (s t)*(γ*cos u-δ*sin u)| ≤ V) :
    let u := θ b-θ a
    |(s b).p i-(rotatedPosition μ (s a) i u+positionCorrection α β u)| ≤ P*|b-a| ∧
    |R μ (s b)*((s b).v i-(s a).v i) -
      (rotatedVelocity μ (s a) i ((s a).v i) u+velocityCorrection γ δ u)| ≤ V*|b-a| := by
  let x := fun t => θ b-θ t
  let v := (s a).v i
  let p := fun t => rotatedPosition μ (s t) i (x t)+positionCorrection α β (x t)
  let q := fun t => rotatedVelocity μ (s t) i v (x t)+velocityCorrection γ δ (x t)
  have first : p b = (s b).p i := by
    simp [p,x,rotatedPosition,positionCorrection,right]
  have last : q b = R μ (s b)*((s b).v i-v) := by
    simp only [q,x,rotatedVelocity,velocityCorrection,left,X,← (at_start i h.finish).2,
      sub_self,sin_zero,cos_zero]
    ring
  have der t ht := derivatives (h t ht) (rate t ht) i v (θ b)
  constructor
  · rw [← first]
    apply estimate (F := p)
    intro t ht
    have d := (rate t ht).const_sub (θ b)
    refine ⟨_,?_,loc t ht⟩
    convert (der t ht).1.add (((d.cos.const_sub 1).const_mul α).add
      ((d.sin.sub d).const_mul β)) using 1
    ring
  · rw [← last]
    apply estimate (F := q)
    intro t ht
    have d := (rate t ht).const_sub (θ b)
    refine ⟨_,?_,vel t ht⟩
    convert (der t ht).2.add ((d.sin.const_mul γ).add ((d.cos.sub_const 1).const_mul δ)) using 1
    ring

include h rate in
/-- Uniform per-radian rates cancel in velocity. A position drift
    proportional to the signed turn count remains. Only deviations
    from those rates enter the two error terms. -/
theorem whole (i : Fin 3) (α β γ δ : ℝ) {P V : ℝ} {k : ℤ}
    (turn : θ b-θ a = k*(2*π))
    (loc : ∀ t ∈ uIcc a b, let u := θ b-θ t
      |positionRate μ (s t) (f t) i u -
        omega μ (s t)*(α*sin u+β*(cos u-1))| ≤ P)
    (vel : ∀ t ∈ uIcc a b, let u := θ b-θ t
      |velocityRate μ (s t) (f t) i ((s a).v i) u -
        omega μ (s t)*(γ*cos u-δ*sin u)| ≤ V) :
    |(s b).p i-(s a).p i+β*(k*(2*π))| ≤ P*|b-a| ∧
    R μ (s b)*|(s b).v i-(s a).v i| ≤ V*|b-a| := by
  have zero : sin ((k:ℝ)*(2*π)) = 0 := by
    simpa only [zero_add,sin_zero] using sin_add_int_mul_two_pi 0 k
  have rp : 0 < R μ (s b) := (match_clock h.finish).2.1.symm ▸ h.finish.shape.initial
  have c := centered h rate i α β γ δ loc vel
  dsimp only at c
  rw [turn] at c
  simp only [rotatedPosition,positionCorrection,rotatedVelocity,velocityCorrection,left,right,
    zero,cos_int_mul_two_pi,X,← (at_start i h.start).2] at c
  constructor
  · exact (congrArg abs (by ring)).le.trans c.1
  · rw [← abs_of_pos rp,← abs_mul]
    exact (congrArg abs (by ring)).le.trans c.2

end Principles.Revolution.Return
