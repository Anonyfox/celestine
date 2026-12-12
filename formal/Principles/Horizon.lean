import Principles.Mutual
import Principles.Cycles

/-! Bootstrap all radial and pairwise bounds at once. No test
    depends on a sampled position after the common epoch. -/
noncomputable section
namespace Principles.Revolution
open Orbit Set Real

variable {ι : Type} [Fintype ι] [DecidableEq ι] {M a b H : ℝ} {m : ι → ℝ}
    {s : ℝ → ι → State} {c : ι → Band} {d : ι → ι → ℝ}

def extra (m : ι → ℝ) (q : ι → State) (i : ι) :=
  field (m i) (q i).p+forcing m q i

variable (sys : System M m s a b) (test : Test M m (s a) H c d) (size : |b-a| ≤ H)
include sys

theorem acceleration (i : ι) {t : ℝ} (ht : t ∈ uIcc a b) (k : Fin 3) :
    HasDerivAt (fun u => (s u i).v k) ((field M (s t i).p + extra m (s t) i) k) t := by
  convert sys.dv t ht i k using 1
  simp only [extra,field,Pi.add_apply]; ring

theorem reserve_cont (c : ι → Band) (d : ι → ι → ℝ) (ij : ι × ι) :
    ContinuousOn (fun t => reserve c d (s t) ij) (uIcc a b) := by
  have pos (i : ι) (k : Fin 3) : ContinuousOn (fun t => (s t i).p k) (uIcc a b) :=
    fun t ht => (sys.dp t ht i k).continuousAt.continuousWithinAt
  have len {p : ℝ → Vec} (co : ∀ k, ContinuousOn (fun t => p t k) (uIcc a b)) :
      ContinuousOn (fun t => length (p t)) (uIcc a b) :=
    (continuousOn_finset_sum _ (fun k _ => (co k).mul (co k))).sqrt
  have r := len (p := fun t => (s t ij.1).p) (pos ij.1)
  unfold reserve
  dsimp only
  apply ContinuousOn.inf ((r.sub continuousOn_const).inf (continuousOn_const.sub r))
  split
  · exact continuousOn_const
  · exact (len (p := fun t => (s t ij.1).p-(s t ij.2).p)
      (fun k => (pos ij.1 k).sub (pos ij.2 k))).sub continuousOn_const

include test
theorem local_arc {t : ℝ} (ht : t ∈ uIcc a b)
    (prior : ∀ u ∈ uIcc a t, ∀ ij, 0 ≤ reserve c d (s u) ij) (i : ι) (le : |t-a| ≤ H) :
    Arc (M+m i) (fun u => s u i) (fun u => forcing m (s u) i) a t := by
  have sub := uIcc_subset_uIcc_left ht
  apply continue_arc (test.fit i).start ((test.fit i).sub le) (fun u hu => sys.sep u (sub hu) i)
  · intro u hu
    exact (margin_continuous (s := fun v => s v i)
      (fun k => (sys.dp u (sub hu) i k).continuousAt)
      (fun k => (sys.dv u (sub hu) i k).continuousAt)
      (sys.sep u (sub hu) i)).continuousWithinAt
  · exact fun u hu e => ⟨e,sys.dp u (sub hu) i,sys.dv u (sub hu) i⟩
  · exact fun u hu => force_bound test (prior u hu) i

theorem local_pair {t : ℝ} (ht : t ∈ uIcc a b)
    (prior : ∀ u ∈ uIcc a t, ∀ ij, 0 ≤ reserve c d (s u) ij)
    (le : |t-a| ≤ H) (i j : ι) (ne : j ≠ i)
    (plan : Nonempty (Crossing M (m i) (m j) H (d i j) (c i) (c j) (s a i) (s a j))) :
    d i j < length ((s t i).p-(s t j).p) := by
  obtain ⟨plan⟩ := plan
  have fi (n : ι) := fun u (hu : u ∈ uIcc a t) => force_bound test (prior u hu) n
  have arc (n : ι) := local_arc sys test ht prior n le
  have li := floor_at (arc i) (test.fit i) le (fi i) plan.left
  have lj := floor_at (arc j) (test.fit j) le (fi j) plan.right
  have low := lt_min plan.left.1 plan.right.1
  have upper (n : ι) : length (s t n).p ≤ (c n).outer :=
    sub_nonneg.mp (le_min_iff.mp (le_min_iff.mp (prior t right_mem_uIcc (n,n))).1).2
  have vi := virial (arc i) (test.fit i) le (fi i) li plan.left.1
  have vj := virial (arc j) (test.fit j) le (fi j) lj plan.right.1
  have pos := (test.pairs i j ne).positive
  rcases plan.route (t-a) le with ⟨h,z,time,pay,gap⟩|out|out
  case inr.inl => exact outside pos (upper i) (upper j) (out.trans_le (sub_le_sub vi.1 vj.2))
  case inr.inr =>
    rw [← length_neg,neg_sub]
    exact outside pos (upper j) (upper i) (out.trans_le (sub_le_sub vj.1 vi.2))
  have mass := sys.solar.le
  have nn (l : ι) : 0 ≤ (c l).extra (m l) :=
    add_nonneg (c l).w.f0 (div_nonneg (sys.masses l) (sq_nonneg _))
  apply separated (p := fun u => (s u i).p-(s u j).p)
    (v := fun u => (s u i).v-(s u j).v) time (div_nonneg mass (pow_pos low 3).le)
    (add_nonneg (nn i) (nn j)) gap pay
  intro u hu
  have sub := uIcc_subset_uIcc_left ht hu
  have dist (l : ι) : (c l).inner ≤ length (s u l).p :=
    sub_nonneg.mp (le_min_iff.mp (le_min_iff.mp (prior u hu (l,l))).1).1
  have ext (l : ι) : length (extra m (s u) l) ≤ (c l).extra (m l) := by
    have e := triangle (field (m l) (s u l).p) (-(forcing m (s u) l))
    rw [sub_neg_eq_add,length_neg] at e
    unfold extra Band.extra
    apply e.trans
    have g := Tide.magnitude (m l) _ _ (c l).pos (dist l)
    rw [abs_of_nonneg (sys.masses l)] at g
    rw [add_comm (c l).w.F]
    exact add_le_add g (force_bound test (prior u hu) l)
  refine ⟨sys.distinct u sub i j ne,fun k => (sys.dp u sub i k).sub (sys.dp u sub j k),
    (field M (s u i).p+extra m (s u) i)-(field M (s u j).p+extra m (s u) j),
    fun k => (acceleration sys i sub k).sub (acceleration sys j sub k),?_⟩
  exact inward _ _ _ _ mass (sys.sep u sub i) (sys.sep u sub j)
    (div_le_div_of_nonneg_left mass (pow_pos low _) (pow_le_pow_left₀ low.le
      ((min_le_left ..).trans (li u hu)) 3))
    (div_le_div_of_nonneg_left mass (pow_pos low _) (pow_le_pow_left₀ low.le
      ((min_le_right ..).trans (lj u hu)) 3)) (add_le_add (ext i) (ext j))

include size
theorem horizon : ∀ t ∈ uIcc a b, ∀ ij, 0 < reserve c d (s t) ij := by
  apply simultaneous (fun ij t => reserve c d (s t) ij) (reserve_cont sys c d)
    (starting test)
  intro t ht prior
  have le := (abs_sub_left_of_mem_uIcc ht).trans size
  apply reserve_pos
  · intro i
    have arc := local_arc sys test ht prior i le
    obtain ⟨lo,hi,e⟩ := arc.elements ((test.fit i).sub le)
      (fun u hu => force_bound test (prior u hu) i) t right_mem_uIcc
    exact (test.fit i).radius arc.finish lo hi e
  · intro i j dif
    exact (test.pairs i j dif).apart.imp_right (Or.imp_right (local_pair sys test ht prior le i j dif))

theorem orbit (i : ι) : Arc (M+m i) (fun u => s u i) (fun u => forcing m (s u) i) a b :=
  local_arc sys test right_mem_uIcc (fun t ht ij => (horizon sys test size t ht ij).le) i size

theorem forces (i : ι) : ∀ t ∈ uIcc a b, length (forcing m (s t) i) ≤ (c i).w.F :=
  fun t ht => force_bound test (fun ij => (horizon sys test size t ht ij).le) i

end Principles.Revolution



