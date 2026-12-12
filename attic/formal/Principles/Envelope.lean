import Principles.Barrier
import Principles.Endpoint

/-! A sufficient certificate using one bound F in AU/day² over the arc.
    The proposed E is an upper eccentricity, V a dimensionless upper
    bound on |v|/σ. No intermediate state is an input to the test. -/
noncomputable section
namespace Principles.Orbit
open Set Real Transport

structure Envelope where
  F : ℝ
  E : ℝ
  V : ℝ
  lo : ℝ
  hi : ℝ
  f0 : 0 ≤ F
  e1 : E < 1
  v0 : 0 ≤ V
  speed : 1+E ≤ V^2*(1-E)
  lp : 0 < lo
  hp : 0 < hi

namespace Envelope
variable (w : Envelope)

def U := w.F/w.lo
def K := w.V*w.U
def T := gain*w.U+2*w.K
theorem u0 : 0 ≤ w.U := div_nonneg w.f0 w.lp.le
theorem k0 : 0 ≤ w.K := mul_nonneg w.v0 w.u0
theorem t0 : 0 ≤ w.T := add_nonneg (mul_nonneg gain0 w.u0) (by linarith [w.k0])

structure Fits {μ : ℝ} {s : State} (h : s.Bound μ) (t : ℝ) : Prop where
  lower : w.lo ≤ σ μ s-w.V*w.F*|t|
  upper : σ μ s+w.V*w.F*|t| ≤ w.hi
  inside : h.shape.e+2*w.U*|t| < w.E

def rates {μ : ℝ} (mass : 0 < μ) : Rates :=
  let n := w.hi^3/μ
  { turn := n/(1-w.E)
    work := 3*w.K*n
    shape := 2*w.U
    length := μ/w.lo^2*w.T
    speed := w.hi*w.T
    turn0 := div_nonneg (div_nonneg (pow_nonneg w.hp.le _) mass.le) (sub_pos.mpr w.e1).le
    shape0 := by linarith [w.u0]
    length0 := mul_nonneg (div_nonneg mass.le (sq_nonneg _)) w.t0
    speed0 := mul_nonneg w.hp.le w.t0 }

theorem covers {μ : ℝ} {s : State} {f : Vec} (h : s.Bound μ)
    (force : length f ≤ w.F) (low : w.lo ≤ σ μ s) (high : σ μ s ≤ w.hi)
    (inside : h.shape.e ≤ w.E) : (w.rates h.mass).Covers μ s f := by
  have hs := positive h
  have hm := h.mass
  have uf : length f/σ μ s ≤ w.U := div_le_div₀ w.f0 force w.lp low
  have work := work_speed h f (relative_speed h inside w.v0 w.speed) w.v0 force
  have kk : |k μ s f| ≤ w.K := by
    unfold K U
    rw [← mul_div_assoc,le_div_iff₀ w.lp]
    exact (mul_le_mul_of_nonneg_left low (abs_nonneg _)).trans work
  have nn : mean μ s ≤ w.hi^3/μ :=
    div_le_div_of_nonneg_right (pow_le_pow_left₀ hs.le high 3) hm.le
  have pos : 0 ≤ mean μ s := (match_clock h).1.symm ▸ h.mean.le
  have tt : gain*(length f/σ μ s)+2*|k μ s f| ≤ w.T :=
    add_le_add (mul_le_mul_of_nonneg_left uf gain0) (mul_le_mul_of_nonneg_left kk (by norm_num))
  have base := add_nonneg (mul_nonneg gain0 (div_nonneg
    (show 0 ≤ length f from sqrt_nonneg _) hs.le)) (mul_nonneg (by norm_num : (0:ℝ) ≤ 2)
      (abs_nonneg (k μ s f)))
  constructor
  · have eq : omega μ s = mean μ s/R μ s := by
      have := h.separated
      unfold omega mean R; field_simp
    have lowR : 1-w.E ≤ R μ s := by
      have r := h.shape.lower 0
      simp [Ellipse.radius] at r
      rw [(match_clock h).2.1]; linarith
    rw [eq,abs_of_nonneg (div_nonneg pos (Rpos h).le)]
    exact div_le_div₀ (pos.trans nn) nn (sub_pos.mpr w.e1) lowR
  · rw [abs_mul,abs_mul,abs_neg,abs_of_nonneg (by norm_num : (0:ℝ) ≤ 3),abs_of_nonneg pos]
    exact mul_le_mul (mul_le_mul_of_nonneg_left kk (by norm_num)) nn pos (by linarith [w.k0])
  · exact (eccentricity_force h f).trans (pow_le_pow_left₀
      (mul_nonneg (by norm_num) (div_nonneg (sqrt_nonneg _) hs.le))
      (mul_le_mul_of_nonneg_left uf (by norm_num)) 2)
  · intro i
    have ax : s.axis μ ≤ μ/w.lo^2 := by
      rw [← units h]
      exact div_le_div_of_nonneg_left hm.le (pow_pos w.lp _) (pow_le_pow_left₀ w.lp.le low _)
    exact (response h f i).1.trans (pow_le_pow_left₀ (mul_nonneg h.major.le base)
      (mul_le_mul ax tt base (h.major.le.trans ax)) 2)
  · intro i
    exact (response h f i).2.trans (pow_le_pow_left₀ (mul_nonneg hs.le base)
      (mul_le_mul high tt base w.hp.le) 2)
end Envelope

namespace Arc
variable {μ a b : ℝ} {s : ℝ → State} {f : ℝ → Vec} (h : Arc μ s f a b)
  {w : Envelope} (fit : w.Fits h.start (b-a)) (force : ∀ t ∈ uIcc a b, length (f t) ≤ w.F)
include h fit force

theorem scales {t : ℝ} (ht : t ∈ uIcc a b)
    (inside : ∀ u ∈ uIcc a t, (s u).eccentricity μ ≤ w.E) :
    w.lo ≤ σ μ (s t) ∧ σ μ (s t) ≤ w.hi := by
  have le : |σ μ (s t)-σ μ (s a)| ≤ w.V*w.F*|t-a| := by
    apply estimate (F := fun u => σ μ (s u))
    intro u hu
    have sub := uIcc_subset_uIcc left_mem_uIcc ht hu
    have d := h u sub
    refine ⟨_,d.scale_rate,?_⟩
    rw [abs_mul,abs_neg,abs_of_pos (positive d.bound)]
    exact work_speed d.bound (f u) (relative_speed d.bound (inside u hu) w.v0 w.speed)
      w.v0 (force u sub)
  have size := mul_le_mul_of_nonneg_left (abs_sub_left_of_mem_uIcc ht) (mul_nonneg w.v0 w.f0)
  constructor <;> linarith [fit.lower,fit.upper,(abs_le.mp le).1,(abs_le.mp le).2]

theorem elements : ∀ t ∈ uIcc a b,
    w.lo ≤ σ μ (s t) ∧ σ μ (s t) ≤ w.hi ∧ (s t).eccentricity μ < w.E := by
  let m := fun t => w.E-(s t).eccentricity μ
  have hc : ContinuousOn m (uIcc a b) := by
    have eq : EqOn m (fun t => w.E-√(X μ (s t)^2+Y μ (s t)^2)) (uIcc a b) := by
      intro t ht
      have ht' := (h t ht).bound
      dsimp only
      rw [shape_norm ht',sqrt_sq ht'.shape.nonneg]
      rfl
    apply ContinuousOn.congr _ eq
    intro t ht
    obtain ⟨x,y⟩ := (h t ht).shape_rates
    exact (continuousAt_const.sub
      ((x.continuousAt.pow 2).add (y.continuousAt.pow 2)).sqrt).continuousWithinAt
  have init : 0 < m a := by
    change 0 < w.E-h.start.shape.e
    linarith [fit.inside,mul_nonneg w.u0 (abs_nonneg (b-a))]
  have e : ∀ t ∈ uIcc a b, 0 < m t := by
    apply no_exit hc init
    intro t ht prior
    have arc : Arc μ s f a t := fun u hu => h u (uIcc_subset_uIcc left_mem_uIcc ht hu)
    have upper := arc.eccentricity w.u0 fun u hu => by
      have sub := uIcc_subset_uIcc left_mem_uIcc ht hu
      have low := (h.scales fit force sub fun v hv =>
        sub_nonneg.mp (prior v (uIcc_subset_uIcc left_mem_uIcc hu hv))).1
      exact div_le_div₀ w.f0 (force u sub) w.lp low
    change 0 < w.E-arc.finish.shape.e
    have len := mul_le_mul_of_nonneg_left (abs_sub_left_of_mem_uIcc ht) w.u0
    change arc.finish.shape.e ≤ h.start.shape.e+_ at upper
    linarith [fit.inside]
  intro t ht
  have range := h.scales fit force ht fun u hu =>
    (sub_pos.mp (e u (uIcc_subset_uIcc left_mem_uIcc ht hu))).le
  exact ⟨range.1,range.2,sub_pos.mp (e t ht)⟩

theorem envelope : ∀ t ∈ uIcc a b, (w.rates h.start.mass).Covers μ (s t) (f t) := by
  intro t ht
  obtain ⟨l,u,e⟩ := h.elements fit force t ht
  exact w.covers (h t ht).bound (force t ht) l u e.le

end Arc
end Principles.Orbit
