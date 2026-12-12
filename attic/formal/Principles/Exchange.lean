import Principles.Horizon
import Principles.TidalCurvature

/-! No periodicity assumption on any source. Sum a potential for all
    moving masses. Its oscillation contributes once, independently of
    the number of turns. Source motion is charged separately. -/
noncomputable section
namespace Principles.Revolution
open Real Set Finset Orbit

def swing (m d : ℝ) (x y : Band) :=
  m*x.outer^2/(y.inner^2*d)+m*x.outer^2/(2*y.inner^3)
def variation (m d : ℝ) (x y : Band) :=
  min ((cost m d y.inner x.outer + 2*m*x.outer/y.inner^3)*y.speed)
    (m*(curvature y.inner (min y.inner d)*x.outer^2*y.speed))

theorem limits {m d : ℝ} {x y : Band} {p q : Vec}
    (mass : 0 ≤ m) (pos : 0 < d) (gap : d ≤ length (p-q))
    (small : length p ≤ x.outer) (far : y.inner ≤ length q) :
    -(m*x.outer^2/(2*y.inner^3)) ≤ potential m p q ∧
    potential m p q ≤ m*x.outer^2/(y.inner^2*d) := by
  have yp := y.pos
  have qp := yp.trans_le far
  have pp : 0 ≤ length p := sqrt_nonneg _
  have both := potential_range m p q mass (pos.trans_le gap) qp
  constructor
  · apply le_trans _ both.1
    apply neg_le_neg; gcongr
  · apply both.2.trans; gcongr

theorem drift_source {m d : ℝ} {x y : Band} {p q w : Vec}
    (mass : 0 ≤ m) (pos : 0 < d) (gap : d ≤ length (p-q))
    (small : length p ≤ x.outer) (far : y.inner ≤ length q)
    (speed : length w ≤ y.speed) : |change m p q w| ≤ variation m d x y := by
  have yp := y.pos
  have qp := yp.trans_le far
  have pp : 0 ≤ length p := sqrt_nonneg _
  have wp : 0 ≤ length w := sqrt_nonneg _
  have xo := pp.trans small
  have ys := wp.trans speed
  have pull : length (tide m p q) ≤ cost m d y.inner x.outer := by
    have eq : tide m p q = field m (p-q)-field m (-q) := by
      rw [tide,reverse_field,sub_neg_eq_add]
    rw [eq]
    apply Tide.bound _ _ _ pos yp gap
    · simpa only [length_neg]
    · simpa only [sub_neg_eq_add,sub_add_cancel]
  have grad := gradient_bound m q w qp
  rw [abs_of_nonneg mass] at grad
  have scale : 2*m/length q^3*length w*length p ≤ 2*m*x.outer/y.inner^3*y.speed := by
    rw [show 2*m*x.outer/y.inner^3*y.speed=2*m/y.inner^3*y.speed*x.outer by ring]
    gcongr
  apply le_min
  case h₂ =>
    have D := lt_min yp pos
    have curv : 0 < curvature y.inner (min y.inner d) := by unfold curvature; positivity
    apply (quadratic w mass D ((min_le_left ..).trans far) ((min_le_right ..).trans gap)).trans
    have C : 0 < curvature (length q) (min y.inner d) := by unfold curvature; positivity
    gcongr
    exact decreasing yp D far le_rfl
  unfold change
  rw [add_mul,add_comm]
  apply (abs_sub ..).trans
  exact add_le_add ((cauchy ..).trans ((mul_le_mul_of_nonneg_right grad pp).trans scale))
    ((cauchy ..).trans (mul_le_mul pull speed wp ((show 0 ≤ length _ from sqrt_nonneg _).trans pull)))

variable {ι : Type} [Fintype ι] [DecidableEq ι]

def energy (m : ι → ℝ) (p : ι → State) (i : ι) :=
  ∑ j ∈ univ.erase i, potential (m j) (p i).p (p j).p
def spread (m : ι → ℝ) (c : ι → Band) (d : ι → ι → ℝ) (i : ι) :=
  ∑ j ∈ univ.erase i, swing (m j) (d i j) (c i) (c j)
def movement (m : ι → ℝ) (c : ι → Band) (d : ι → ι → ℝ) (i : ι) :=
  ∑ j ∈ univ.erase i, variation (m j) (d i j) (c i) (c j)

variable {M a b H : ℝ} {m : ι → ℝ} {s : ℝ → ι → State} {c : ι → Band} {d : ι → ι → ℝ}
    (sys : System M m s a b) (test : Test M m (s a) H c d) (size : |b-a| ≤ H)
include sys test size

theorem state {t : ℝ} (ht : t ∈ uIcc a b) (i : ι) :
    Within (c i) (s t i).p ∧ length (s t i).v ≤ (c i).speed ∧
    σ (M+m i) (s t i) ≤ (c i).w.hi := by
  have arc := orbit sys test size i
  have h := (arc t ht).bound
  obtain ⟨lo,hi,e⟩ := arc.elements ((test.fit i).sub size) (forces sys test size i) t ht
  exact ⟨(test.fit i).radius h lo hi e,(relative_speed h e.le (c i).w.v0 (c i).w.speed).trans
    (mul_le_mul_of_nonneg_left hi (c i).w.v0),hi⟩

theorem gap_at {t : ℝ} (ht : t ∈ uIcc a b) {i j : ι} (dif : j ≠ i) :
    d i j ≤ length ((s t i).p-(s t j).p) := by
  have e := (lt_min_iff.mp (horizon sys test size t ht (i,j))).2
  simp only [if_neg dif] at e
  exact (sub_pos.mp e).le

theorem oscillation (i : ι) (t : ℝ) (ht : t ∈ uIcc a b) :
    |energy m (s t) i-energy m (s a) i| ≤ spread m c d i := by
  rw [energy,energy,← sum_sub_distrib]
  apply (abs_sum_le_sum_abs ..).trans
  apply sum_le_sum
  intro j hj
  have dif := (mem_erase.mp hj).1
  have bounds := fun u hu => limits (x := c i) (y := c j) (sys.masses j)
    (test.pairs i j dif).positive (gap_at sys test size (t := u) hu dif)
    (state sys test size hu i).1.2.le (state sys test size hu j).1.1.le
  obtain ⟨a1,a2⟩ := bounds a left_mem_uIcc
  obtain ⟨b1,b2⟩ := bounds t ht
  unfold swing; exact abs_le.mpr ⟨by linarith,by linarith⟩

theorem exchange (i : ι) (t : ℝ) (ht : t ∈ uIcc a b) :
    ∃ z, HasDerivAt (fun u => energy m (s u) i) (dot (s t i).v (forcing m (s t) i)+z) t ∧
      |z| ≤ movement m c d i := by
  let row := fun j => change (m j) (s t i).p (s t j).p (s t j).v
  refine ⟨∑ j ∈ univ.erase i, row j,?_,?_⟩
  · have eq : dot (s t i).v (forcing m (s t) i) = ∑ j ∈ univ.erase i,
        dot (s t i).v (tide (m j) (s t i).p (s t j).p) := by
      simp only [forcing,dot,sum_apply,mul_sum]
      rw [sum_comm]
    rw [eq,← sum_add_distrib]
    apply HasDerivAt.fun_sum
    intro j hj
    exact power (p := fun u => (s u i).p) (q := fun u => (s u j).p)
      _ (sys.dp t ht i) (sys.dp t ht j) (sys.sep t ht j) (sys.distinct t ht i j (mem_erase.mp hj).1)
  · apply (abs_sum_le_sum_abs ..).trans
    apply sum_le_sum
    intro j hj
    have dif := (mem_erase.mp hj).1
    exact drift_source (sys.masses j) (test.pairs i j dif).positive (gap_at sys test size ht dif)
      (state sys test size ht i).1.2.le (state sys test size ht j).1.1.le
      (state sys test size ht j).2.1

end Principles.Revolution



