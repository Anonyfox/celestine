import Principles.Gravity
import Mathlib.Analysis.SpecialFunctions.Sqrt
import Mathlib.Topology.MetricSpace.Contracting
import Mathlib.Analysis.SpecialFunctions.Trigonometric.ArctanDeriv

/-! Geometric propagation of light in a fixed inertial frame. The target
    is at emission, the observer at reception. No optical or relativistic
    deflection in this layer. All trajectories use the same time scale. -/
noncomputable section
namespace Principles
open scoped NNReal
open Asymptotics Topology

theorem cauchy (p q : Vec) : |dot p q| ≤ length p*length q := by
  have h : (dot p q)^2 ≤ dot p p * dot q q := by
    simpa [dot,sq] using Finset.sum_mul_sq_le_sq_mul_sq Finset.univ p q
  rw [← length_sq,← length_sq,← mul_pow] at h
  have pos : 0 ≤ length p*length q := by unfold length; positivity
  nlinarith [sq_abs (dot p q),abs_nonneg (dot p q)]

theorem reverse_triangle (p q : Vec) : |length p-length q| ≤ length (p-q) := by
  have aux : dot (p-q) (p-q) = dot p p+dot q q-2*dot p q := by
    simp only [dot,Finset.mul_sum,← Finset.sum_add_distrib,← Finset.sum_sub_distrib,Pi.sub_apply]
    apply Finset.sum_congr rfl
    intro i _
    ring
  rw [← length_sq,← length_sq,← length_sq] at aux
  have pos : 0 ≤ length (p-q) := Real.sqrt_nonneg _
  nlinarith [(abs_le.mp (cauchy p q)).2,sq_abs (length p-length q),
    abs_nonneg (length p-length q)]

theorem length_rate (r : ℝ → Vec) (v : Vec) (t : ℝ)
    (h : ∀ i, HasDerivAt (fun s => r s i) (v i) t) (pos : 0 < length (r t)) :
    HasDerivAt (fun s => length (r s)) (dot (r t) v/length (r t)) t := by
  have hq : HasDerivAt (fun s => dot (r s) (r s)) (2*dot (r t) v) t := by
    unfold dot
    rw [Finset.mul_sum]
    apply HasDerivAt.fun_sum
    intro i _
    convert (h i).mul (h i) using 1
    ring
  have hg : dot (r t) (r t) ≠ 0 := by rw [← length_sq]; positivity
  convert hq.sqrt hg using 1
  unfold length
  ring

structure Light where
  target : ℝ → State
  observer : ℝ → State
  c : ℝ
  positive : 0 < c
  k : ℝ≥0
  slow : k < 1
  travel : ∀ a b, length ((target a).p-(target b).p) ≤ c*k*|a-b|

namespace Light
variable (l : Light)
def ray (t d : ℝ) := (l.target (t-d)).p-(l.observer t).p
def update (t d : ℝ) := length (l.ray t d)/l.c

theorem contracts (t : ℝ) : ContractingWith l.k (l.update t) := by
  refine ⟨l.slow,LipschitzWith.of_dist_le_mul fun a b => ?_⟩
  rw [Real.dist_eq,Real.dist_eq,update,update,← sub_div,abs_div,abs_of_pos l.positive,
      div_le_iff₀ l.positive]
  apply (reverse_triangle _ _).trans
  unfold ray
  rw [sub_sub_sub_cancel_right]
  have h := l.travel (t-a) (t-b)
  rw [show t-a-(t-b) = -(a-b) by ring,abs_neg] at h
  linarith

def delay (t : ℝ) := ContractingWith.fixedPoint (l.update t) (l.contracts t)
theorem solution (t : ℝ) : l.update t (l.delay t) = l.delay t :=
  (l.contracts t).fixedPoint_isFixedPt

theorem unique (t d : ℝ) (h : l.update t d = d) : d = l.delay t :=
  (l.contracts t).fixedPoint_unique h

theorem steps (t : ℝ) (n : ℕ) :
    |(l.update t)^[n] 0-l.delay t| ≤ l.update t 0 * (l.k:ℝ)^n / (1-l.k) := by
  have pos : 0 ≤ l.update t 0 := div_nonneg (Real.sqrt_nonneg _) l.positive.le
  simpa only [Real.dist_eq,zero_sub,abs_neg,abs_of_nonneg pos,delay] using
    (l.contracts t).apriori_dist_iterate_fixedPoint_le 0 n

/-- Differentiate the fixed point without assuming the delay differentiable
    or unrolling a fixed number of light-time iterations. An affine candidate
    with vanishing first-order residual has the same tangent as the solution. -/
theorem implicit_rate (t v : ℝ)
    (good : HasDerivAt (fun s => l.update s (l.delay t+(s-t)*v)) v t) :
    HasDerivAt l.delay v t := by
  let a := fun s => l.delay t+(s-t)*v
  have ha : HasDerivAt a v t := by
    simpa [a] using (((hasDerivAt_id' t).sub_const t).mul_const v).const_add (l.delay t)
  have small : HasDerivAt (fun s => (a s-l.update s (a s))/(1-l.k)) 0 t := by
    simpa [a] using (ha.sub good).div_const (1-(l.k:ℝ))
  have s := hasDerivAt_iff_isLittleO.mp small
  have eq : a t = l.delay t := by simp [a]
  simp only [eq,solution,sub_self,zero_div,smul_zero,sub_zero] at s
  apply hasDerivAt_iff_isLittleO.mpr
  apply IsBigO.trans_isLittleO _ s
  apply isBigO_of_le
  intro u
  have pos : 0 < 1-(l.k:ℝ) := sub_pos.mpr (by exact_mod_cast l.slow)
  have h := (l.contracts u).dist_fixedPoint_le (a u)
  rw [Real.dist_eq,Real.dist_eq,abs_sub_comm (a u) (ContractingWith.fixedPoint _ _)] at h
  simp only [Real.norm_eq_abs,smul_eq_mul,abs_div,abs_of_pos pos,sub_sub]
  exact h

def line (t : ℝ) := l.ray t (l.delay t)
def emission (t : ℝ) := l.target (t-l.delay t)
def lagRate (t : ℝ) :=
  dot (l.line t) ((l.emission t).v-(l.observer t).v) /
    (l.c*length (l.line t)+dot (l.line t) (l.emission t).v)

theorem delay_rate (t : ℝ) (hr : 0 < length (l.line t))
    (hv : length (l.emission t).v < l.c)
    (ht : ∀ i, HasDerivAt (fun u => (l.target u).p i) ((l.emission t).v i) (t-l.delay t))
    (ho : ∀ i, HasDerivAt (fun u => (l.observer u).p i) ((l.observer t).v i) t) :
    HasDerivAt l.delay (l.lagRate t) t := by
  let r := l.line t
  let v := (l.emission t).v
  let b := (l.observer t).v
  let d := l.lagRate t
  let f := fun u => l.ray u (l.delay t+(u-t)*d)
  let w : Vec := fun i => v i*(1-d)-b i
  have he : f t = r := by simp [f,r,line]
  have df : ∀ i, HasDerivAt (fun u => f u i) (w i) t := by
    intro i
    have hu : HasDerivAt (fun u => u-(l.delay t+(u-t)*d)) (1-d) t := by
      let g := hasDerivAt_id' t
      simpa using g.sub (((g.sub_const t).mul_const d).const_add (l.delay t))
    have hj : HasDerivAt (fun u => (l.target u).p i) (v i) (t-(l.delay t+(t-t)*d)) := by
      simpa [v] using ht i
    exact (hj.comp t hu).sub (ho i)
  apply implicit_rate
  have result := (length_rate f w t df (by rw [he]; exact hr)).div_const l.c
  rw [he] at result
  have den : 0 < l.c*length r+dot r v := by
    have bound := (abs_le.mp (cauchy r v)).1
    have lt : length r*length v < length r*l.c := mul_lt_mul_of_pos_left hv hr
    linarith
  have diff : dot r w = dot r (v-b)-d*dot r v := by
    simp only [dot,w,Pi.sub_apply,Finset.mul_sum,← Finset.sum_sub_distrib]
    apply Finset.sum_congr rfl
    intro i _
    ring
  have eq : d = dot r w/length r/l.c := by
    rw [diff]
    change 0 < length r at hr
    have h := l.positive
    have defn : d = dot r (v-b)/(l.c*length r+dot r v) := rfl
    rw [defn]
    field_simp
    ring
  rw [← eq] at result
  exact result

def velocity (t : ℝ) : Vec := fun i =>
  (l.emission t).v i*(1-l.lagRate t)-(l.observer t).v i

theorem line_rate (t : ℝ) (hr : 0 < length (l.line t))
    (hv : length (l.emission t).v < l.c)
    (ht : ∀ i, HasDerivAt (fun u => (l.target u).p i) ((l.emission t).v i) (t-l.delay t))
    (ho : ∀ i, HasDerivAt (fun u => (l.observer u).p i) ((l.observer t).v i) t) (i : Fin 3) :
    HasDerivAt (fun u => l.line u i) (l.velocity t i) t := by
  have ds : HasDerivAt (fun u => u-l.delay u) (1-l.lagRate t) t :=
    (hasDerivAt_id' t).sub (l.delay_rate t hr hv ht ho)
  have h := (ht i).comp t ds
  exact h.sub (ho i)

end Light
end Principles
