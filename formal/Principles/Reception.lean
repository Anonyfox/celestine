import Principles.Optics
import Principles.Control

/-! Localize the geometric light equation. Extend the target by its
    endpoint positions only to invoke the fixed-point theorem. Prove
    that neither endpoint is sampled by the physical solution. -/
noncomputable section
namespace Principles.Reception
open Set Optics Topology
open scoped NNReal

structure Segment (q : ℝ → State) (c : ℝ) where
  a : ℝ
  b : ℝ
  order : a < b
  k : ℝ≥0
  slow : k < 1
  positive : 0 < c
  motion : ∀ t ∈ Icc a b, tracks q t
  bound : ∀ t ∈ Icc a b, length (q t).v ≤ c*k

namespace Segment
variable {q : ℝ → State} {c : ℝ} (s : Segment q c)

def clip (t : ℝ) := max s.a (min s.b t)
theorem inside (t : ℝ) : s.clip t ∈ Icc s.a s.b :=
  ⟨le_max_left ..,max_le s.order.le (min_le_left ..)⟩
theorem unchanged {t : ℝ} (ht : t ∈ Icc s.a s.b) : s.clip t = t := by
  rw [clip,min_eq_right ht.2,max_eq_right ht.1]

theorem stable (u v : ℝ) : |s.clip u-s.clip v| ≤ |u-v| := by
  have h (x y : ℝ) (le : x ≤ y) : s.clip x ≤ s.clip y ∧ s.clip y-s.clip x ≤ y-x := by
    refine ⟨max_le_max le_rfl (min_le_min le_rfl le),?_⟩
    unfold clip
    simp only [max_def,min_def]
    split_ifs <;> linarith
  rcases le_total u v with hv|hu
  · rw [abs_of_nonpos (sub_nonpos.mpr (h u v hv).1),abs_of_nonpos (sub_nonpos.mpr hv)]
    linarith [(h u v hv).2]
  · rw [abs_of_nonneg (sub_nonneg.mpr (h v u hu).1),abs_of_nonneg (sub_nonneg.mpr hu)]
    exact (h v u hu).2

def light (o : ℝ → State) : Light where
  target t := q (s.clip t)
  observer := o
  c := c
  positive := s.positive
  k := s.k
  slow := s.slow
  travel := by
    intro x y
    have sub : uIcc (s.clip y) (s.clip x) ⊆ Icc s.a s.b := by
      exact Icc_subset_Icc (le_min (s.inside y).1 (s.inside x).1)
        (max_le (s.inside y).2 (s.inside x).2)
    have d : Control.Rate (fun u => (q u).p-(q (s.clip y)).p)
        (fun u => (q u).v) (s.clip y) (s.clip x) :=
      fun u hu i => (s.motion u (sub hu) i).sub_const _
    have bound := Control.first d (A := c*s.k) (fun u hu _ => s.bound u (sub hu))
    rw [sub_self,show length 0 = 0 by simp [length,dot],zero_add,mul_comm] at bound
    exact bound.trans (mul_le_mul_of_nonneg_left (s.stable x y) (mul_nonneg s.positive.le s.k.coe_nonneg))

/-- The extra history needed follows from reception range and the
    speed bound. All comparisons are in TDB days. -/
def ready (o : ℝ → State) (u : ℝ) :=
  u ∈ Ioo s.a s.b ∧ length ((q u).p-(o u).p)/c/(1-(s.k:ℝ)) < u-s.a

variable {o : ℝ → State} {u : ℝ}

theorem emission (h : s.ready o u) : u-(s.light o).delay u ∈ Ioo s.a s.b := by
  let l := s.light o
  have lag : 0 ≤ l.delay u := by
    rw [← l.solution u]; exact div_nonneg (Real.sqrt_nonneg _) s.positive.le
  have init : l.update u 0 = length ((q u).p-(o u).p)/c := by
    simp only [l,light,Light.update,Light.ray,sub_zero,s.unchanged (Ioo_subset_Icc_self h.1)]
  have e := l.steps u 0
  rw [Function.iterate_zero_apply,zero_sub,abs_neg,abs_of_nonneg lag,pow_zero,mul_one,init] at e
  have early : l.delay u < u-s.a := e.trans_lt h.2
  change u-l.delay u ∈ _
  exact ⟨by linarith,by linarith [h.1.2]⟩

theorem actual (h : s.ready o u) :
    let l := s.light o
    l.line u = (q (u-l.delay u)).p-(o u).p ∧
    length (l.line u)/c = l.delay u ∧
    tracks l.target (u-l.delay u) ∧ length (l.emission u).v < c := by
  intro l
  let t := u-l.delay u
  have e : t ∈ Ioo s.a s.b := s.emission h
  have it := Ioo_subset_Icc_self e
  have agree : l.target t = q t := congrArg q (s.unchanged it)
  refine ⟨congrArg (fun z : State => z.p-(o u).p) agree,l.solution u,?_,?_⟩
  · intro j
    change HasDerivAt (fun z => (l.target z).p j) ((l.target t).v j) t
    rw [agree]
    apply (s.motion t it j).congr_of_eventuallyEq
    filter_upwards [isOpen_Ioo.mem_nhds e] with z hz
    exact congrArg (fun x => (q x).p j) (s.unchanged (Ioo_subset_Icc_self hz))
  · change length (l.target t).v < c
    rw [agree]
    have k : (s.k:ℝ) < 1 := by exact_mod_cast s.slow
    exact (s.bound t it).trans_lt (mul_lt_of_lt_one_right s.positive k)

theorem unique (h : s.ready o u) (d : ℝ) (inside : u-d ∈ Icc s.a s.b)
    (solution : length ((q (u-d)).p-(o u).p)/c = d) : d = (s.light o).delay u := by
  have _inside := s.emission h
  apply Light.unique
  simp only [Light.update,Light.ray,light,s.unchanged inside]
  exact solution

end Segment
end Principles.Reception
