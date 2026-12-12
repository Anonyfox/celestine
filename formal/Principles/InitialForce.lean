import Principles.LocalOrbit

/-! Initial acceleration as a shared coefficient for a short scan.
    Evaluate the disturbing acceleration once in AU/day². V, D, R are
    distances in AU. The fraction c of the certified interval scales
    both displacements without recomputing inverse cubes. -/
noncomputable section
namespace Principles.Revolution
open Real Set Orbit Finset

def price (m v r : ℝ) := 2*|m|/(r-v)^3*v

theorem shift {p q : Vec} {r v c : ℝ} (m : ℝ) (cu : c ≤ 1) (vn : 0 ≤ v) (start : r ≤ length p)
    (room : v < r) (move : length (q-p) ≤ c*v) :
    length (field m q-field m p) ≤ c*price m v r := by
  have small := move.trans (mul_le_of_le_one_left vn cu)
  have pos := sub_pos.mpr room
  have gap : r-v ≤ length q := by
    linarith [(abs_le.mp ((reverse_triangle q p).trans small)).1]
  unfold price
  rw [mul_left_comm c]
  exact (stability m q p _ pos gap (by linarith)).trans
    (mul_le_mul_of_nonneg_left move (by positivity))

variable {ι : Type} [Fintype ι] [DecidableEq ι] {M a b H : ℝ} {m : ι → ℝ}
    {s : ℝ → ι → State} {c : ι → Band} {d : ι → ι → ℝ}
    (sys : System M m s a b) (test : Test M m (s a) H c d) (size : |b-a| ≤ H)

include sys test size

theorem travel {t : ℝ} (ht : t ∈ uIcc a b) {V : ℝ} (i : ι)
    (limit : |b-a| * (c i).speed ≤ V) : length ((s t i).p-(s a i).p) ≤ V := by
  have dr : Control.Rate (fun u => (s u i).p-(s a i).p) (fun u => (s u i).v) a t :=
    fun u hu k => (sys.dp u (uIcc_subset_uIcc_left ht hu) i k).sub_const _
  have bound := Control.first dr (A := (c i).speed) fun u hu _ =>
    (state sys test size (uIcc_subset_uIcc_left ht hu) i).2.1
  have vn : 0 ≤ (c i).speed := mul_nonneg (c i).w.v0 (c i).w.hp.le
  rw [sub_self,show length 0 = 0 by simp [length,dot],zero_add] at bound
  exact bound.trans ((mul_le_mul_of_nonneg_right (abs_sub_left_of_mem_uIcc ht) vn).trans limit)

theorem variation_bound {V R : ι → ℝ} {D : ι → ι → ℝ} {u : ℝ}
    (cu : u ≤ 1) (vn : ∀ i, 0 ≤ V i)
    (limit : ∀ i, |b-a| * (c i).speed ≤ u*V i)
    (radii : ∀ i, V i < R i ∧ R i ≤ length (s a i).p)
    (gaps : ∀ i j, j ≠ i → V i+V j < D i j ∧ D i j ≤ length ((s a i).p-(s a j).p))
    (i : ι) (t : ℝ) (ht : t ∈ uIcc a b) :
    length (forcing m (s t) i-forcing m (s a) i) ≤
      u * ∑ j ∈ univ.erase i, (price (m j) (V i+V j) (D i j)+price (m j) (V j) (R j)) := by
  rw [forcing,forcing,← sum_sub_distrib,Finset.mul_sum]
  apply (Control.length_sum ..).trans
  apply sum_le_sum
  intro j hj
  rw [mul_add]
  have moved (k : ι) := travel sys test size ht k (limit k)
  have both : length ((s t i).p-(s t j).p-((s a i).p-(s a j).p)) ≤ u*(V i+V j) := by
    rw [sub_sub_sub_comm,mul_add]
    exact (triangle ..).trans (add_le_add (moved i) (moved j))
  obtain ⟨near,far⟩ := gaps i j (mem_erase.mp hj).1
  unfold tide
  rw [add_sub_add_comm]
  have add (x y : Vec) : length (x+y) ≤ length x+length y := by
    simpa only [sub_neg_eq_add,length_neg] using triangle x (-y)
  exact (add ..).trans (add_le_add (shift _ cu (add_nonneg (vn i) (vn j)) far near both)
    (shift _ cu (vn j) (radii j).2 (radii j).1 (moved j)))

end Principles.Revolution

