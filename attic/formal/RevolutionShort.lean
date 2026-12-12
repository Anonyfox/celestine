import RevolutionTest
import Principles.LocalOrbit

/-! Simultaneous high-precision envelopes, without solving for the
    motion of any other body at the requested time. -/
noncomputable section
namespace Full
open Principles Principles.Revolution Principles.Orbit Set
set_option maxHeartbeats 2000000
set_option maxRecDepth 8192

def radiusBudget (b : Box) := min (666/10^12) (124/10^11*b.l)

def shortTest (p : Seed) (b : Box) (u : ℚ) := decide (
  0 < u ∧ u/1440 ≤ 176 ∧ 0 < p.gm ∧ p.gm ≤ 297/10^6 ∧
  3/10 ≤ b.l ∧ b.e ≤ 2/5 ∧ 27/10^4 ≤ b.lo ∧ b.hi ≤ 28/1000 ∧
  (u/1440)^2/2*(b.f+2/10^11) < radiusBudget b ∧
  u/1440*(b.f+2/10^11) ≤ 808/10^11)

-- Generate witnesses by integer bisection. The search itself is
-- untrusted. Both inequalities at the answer and rejection of the
-- next minute are checked independently by kernel reduction.
def sqrtBits (n : ℕ) : ℕ → ℕ
  | 0 => 0
  | k+1 =>
    let base := 2*sqrtBits (n/4) k
    if (base+1)^2 ≤ n then base+1 else base

def minutes (i : Full.Id) : ℚ :=
  let b := boxes i
  let a := b.f+2/10^11
  let x := 2*radiusBudget b*1440^2/a
  let v := 808/10^11*1440/a
  (min (sqrtBits ((x.num.toNat-1)/x.den) 11) (v.num.toNat/v.den) : ℕ)

theorem short_conditions : ∀ i, shortTest (seeds i) (boxes i) (minutes i) = true := by
  decide +kernel

theorem shared_window : (∀ i, 39 ≤ minutes i) ∧ minutes 18 = 39 := by
  decide +kernel

theorem next_minute : ∀ i, shortTest (seeds i) (boxes i) (minutes i+1) = false := by
  decide +kernel

-- For reporting only. Both adjacent results above use kernel reduction.
#eval (List.finRange 26).map fun i => (minutes i).num

structure Span (μ t : ℝ) (c : Band) : Prop where
  size : |t| ≤ 176
  high : μ ≤ 297/10^6
  solar : 3/10 ≤ c.inner
  ecc : c.w.E ≤ 2/5
  lo : 27/10^4 ≤ c.w.lo
  hi : c.w.hi ≤ 28/1000
  dist : |t|^2/2*(c.w.F+2/10^11) < min (666/10^12) (124/10^11*c.inner)
  speed : |t| * (c.w.F+2/10^11) ≤ 808/10^11

theorem span {p : Seed} {b : Box} {u : ℚ} {t : ℝ} (hv : valid b)
    (test : shortTest p b u) (size : |t| ≤ (u:ℝ)/1440) :
    Span p.gm t (band b hv) := by
  simp only [shortTest,decide_eq_true_eq] at test
  obtain ⟨_,d,_,m,l,e,lo,hi,x,y⟩ := test
  have nn : 0 ≤ (b.f:ℝ) := (band b hv).w.f0
  constructor
  · exact size.trans (by exact_mod_cast d)
  · have g := (Rat.cast_le (K := ℝ)).mpr m; push_cast at g; exact g
  · have g := (Rat.cast_le (K := ℝ)).mpr l; push_cast at g; exact g
  · have g := (Rat.cast_le (K := ℝ)).mpr e; push_cast at g; exact g
  · have g := (Rat.cast_le (K := ℝ)).mpr lo; push_cast at g; exact g
  · have g := (Rat.cast_le (K := ℝ)).mpr hi; push_cast at g; exact g
  · have g := (Rat.cast_lt (K := ℝ)).mpr x
    unfold radiusBudget at g
    push_cast at g
    exact lt_of_le_of_lt (by simp only [band]; gcongr) g
  · exact (mul_le_mul_of_nonneg_right size (show 0 ≤ (b.f:ℝ)+2/10^11 by positivity)).trans
      (by have g := (Rat.cast_le (K := ℝ)).mpr y; push_cast at g; exact g)

/-- Euclidean distance in AU, speed in AU/day per axis. The angular
    cap applies to heliocentric direction. -/
theorem projection (p q : Vec) {L : ℝ} (lo : 3/10 ≤ L) (size : L ≤ length q)
    (close : length (q-p) < min (66842/10^14) (124/10^11*L)+2*(41*tolerance)) :
    length (q-p)*149597870700 < 100 ∧ 0 < dot p q ∧
    acuteAngle p q * 648000 / Real.pi < 26/100000 := by
  unfold tolerance at close
  constructor
  · linarith [min_le_left (66842/10^14 : ℝ) (124/10^11*L)]
  have dist : length (p-q) ≤ 1241/10^12*L := by
    rw [← length_neg,neg_sub]
    linarith [min_le_right (66842/10^14 : ℝ) (124/10^11*L)]
  obtain ⟨pos,dir⟩ := direction p q dist (by linarith)
  have lower : 999/1000*L ≤ Real.sqrt (length q^2-(1241/10^12*L)^2) := by
    apply Real.le_sqrt_of_sq_le
    linarith [pow_le_pow_left₀ (by linarith) size 2,sq_nonneg L]
  have ratio : 1241/10^12*L/Real.sqrt (length q^2-(1241/10^12*L)^2) ≤ 125/10^11 := by
    rw [div_le_iff₀ (by linarith : 0 < Real.sqrt (length q^2-(1241/10^12*L)^2))]
    linarith
  have slope := Transport.estimate (F := Real.arctan) (B := 1) (a := 0) (b := 125/10^11)
    fun t _ => ⟨_,Real.hasDerivAt_arctan t,by
      rw [abs_of_pos (by positivity),div_le_iff₀ (by positivity)]; nlinarith⟩
  rw [Real.arctan_zero,sub_zero,sub_zero,abs_of_pos (by norm_num : (0:ℝ)<125/10^11)] at slope
  refine ⟨pos,?_⟩
  rw [div_lt_iff₀ Real.pi_pos]
  linarith [Real.pi_gt_d2,dir.trans (Real.arctan_le_arctan ratio),(abs_le.mp slope).2]

theorem geometry {μ a b t : ℝ} {s : ℝ → State} {f : ℝ → Vec} {c : Band}
    (h : Arc μ s f a b) (test : Fits c μ 176 (s a)) (lim : Span μ t c)
    (time : |b-a| ≤ 176) (perturb : ∀ t ∈ uIcc a b, length (f t) ≤ c.w.F) :
    c.inner ≤ (s a).axis μ*(1-h.start.shape.e) ∧ (s a).axis μ ≤ 41 ∧
    h.start.shape.e ≤ 1/2 ∧ 4*σ μ (s a)*tolerance/driftRadius h.start (b-a) ≤ 1/10^15 := by
  obtain ⟨l,u,e⟩ := h.elements (test.sub time) perturb a left_mem_uIcc
  have ecc : h.start.shape.e < c.w.E := e
  have lp := c.pos
  have hm := h.start.mass
  have hs := positive h.start
  have low := lim.lo.trans l
  have high := u.trans lim.hi
  have mid := lim.high
  have peri : c.inner ≤ (s a).axis μ*(1-h.start.shape.e) := by
    rw [← units h.start,div_mul_eq_mul_div,le_div_iff₀ (by positivity)]
    linarith [test.lower,mul_le_mul_of_nonneg_left (pow_le_pow_left₀ hs.le u 2) lp.le,
      mul_lt_mul_of_pos_left ecc hm]
  have axis : (s a).axis μ ≤ 41 := by
    rw [← units h.start,div_le_iff₀ (by positivity)]
    linarith [pow_le_pow_left₀ (by norm_num) low 2]
  have small : h.start.shape.e ≤ 1/2 := by linarith [lim.ecc]
  have range := drift_range h.start small (b-a)
  have err := (abs_le.mp range.1).1
  unfold tolerance at err
  have dist : 1-h.start.shape.e ≤ distance h.start (b-a) := h.start.shape.lower _
  have ok : 4*σ μ (s a)*tolerance/driftRadius h.start (b-a) ≤ 1/10^15 := by
    rw [div_le_iff₀ range.2]
    unfold tolerance
    linarith
  exact ⟨peri,axis,small,ok⟩

theorem short_bound {μ a b : ℝ} {s : ℝ → State} {f : ℝ → Vec} {c : Band}
    (h : Arc μ s f a b) (test : Fits c μ 176 (s a)) (lim : Span μ (b-a) c)
    (inner : ∀ t ∈ uIcc a b, c.inner ≤ length (s t).p)
    (perturb : ∀ t ∈ uIcc a b, length (f t) ≤ c.w.F) :
    let q := drift test.start (b-a)
    length ((s b).p-q.p)*149597870700 < 100 ∧ 0 < dot q.p (s b).p ∧
    acuteAngle q.p (s b).p * 648000 / Real.pi < 26/100000 ∧
    ∀ j, |(s b).v j-q.v j| * 149597870700/86400 < 14/1000 := by
  intro q
  have lp := c.pos
  have hm := h.start.mass
  obtain ⟨peri,axis,small,ok⟩ := geometry h test lim lim.size perturb
  have acc : 2*μ/c.inner^3*min (666/10^12) (124/10^11*c.inner)+c.w.F ≤ c.w.F+2/10^11 := by
    have cap : 2*μ/c.inner^3*(666/10^12) ≤ 2/10^11 := by
      rw [div_mul_eq_mul_div,div_le_iff₀ (by positivity)]
      linarith [lim.high,pow_le_pow_left₀ (by norm_num) lim.solar 3]
    linarith [mul_le_mul_of_nonneg_left (min_le_left (666/10^12 : ℝ) (124/10^11*c.inner))
      (show 0 ≤ 2*μ/c.inner^3 by positivity)]
  obtain ⟨p,v⟩ := short_skip h lp inner peri perturb (by linarith [c.w.f0]) acc lim.dist small
  have obs := projection q.p (s b).p lim.solar (inner b right_mem_uIcc)
    (p.trans_le (add_le_add (min_le_min (by norm_num) le_rfl) (by unfold tolerance; linarith)))
  refine ⟨obs.1,obs.2.1,obs.2.2,?_⟩
  intro j
  linarith [(v j).trans (add_le_add lim.speed ok)]

/-- The angular error is heliocentric. The velocity error is per Cartesian component. -/
theorem precise {a b : ℝ} {s : ℝ → Full.Id → State} (sys : System central masses s a b)
    (seed : s a = initial) (i : Full.Id) (time : |b-a| ≤ (minutes i:ℝ)/1440) :
    let q := drift (certifiedTest.fit i).start (b-a)
    length ((s b i).p-q.p)*149597870700 < 100 ∧ 0 < dot q.p (s b i).p ∧
    acuteAngle q.p (s b i).p * 648000 / Real.pi < 26/100000 ∧
    ∀ j, |(s b i).v j-q.v j| * 149597870700/86400 < 14/1000 := by
  have test : Test central masses (s a) Full.horizon rings distances := seed.symm ▸ certifiedTest
  have lim : Span ((central:ℝ)+masses i) (b-a) (rings i) := by
    rw [masses,mass,Rat.cast_sub,add_sub_cancel]
    exact span _ (short_conditions i) time
  have size : |b-a| ≤ (Full.horizon:ℝ) := by norm_num [Full.horizon]; exact lim.size
  have tf := test.fit i
  norm_num [Full.horizon] at tf
  have h := short_bound (orbit sys test size i) tf lim
    (fun _ ht => (state sys test size ht i).1.1.le) (forces sys test size i)
  have eq : drift tf.start (b-a) = drift (certifiedTest.fit i).start (b-a) := by
    congr 1
    exact congrFun seed i
  dsimp only at h
  rw [eq] at h
  exact h
end Full
#print axioms Full.precise
