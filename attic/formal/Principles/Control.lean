import Principles.Remainder
import Principles.Stability

/-! A posteriori control of a candidate trajectory in either direction.
    The input curves are *errors* of Cartesian position, velocity and
    acceleration. They need no derivatives beyond the second. -/
noncomputable section
namespace Principles.Control
open Set

def Rate (r v : ℝ → Vec) (x y : ℝ) :=
  ∀ t ∈ uIcc x y, ∀ i, HasDerivAt (fun s => r s i) (v t i) t

variable {x y : ℝ} {r v a : ℝ → Vec}

theorem projected (h : Rate r v x y) (d : Vec) {t : ℝ} (ht : t ∈ uIcc x y) :
    HasDerivAt (fun s => dot d (r s)) (dot d (v t)) t := by
  unfold dot
  exact HasDerivAt.fun_sum fun i _ => (h t ht i).const_mul _

theorem scalar (dr : Rate r v x y) (dv : Rate v a x y) (h : x ≠ y) (d : Vec) :
    ∃ t ∈ uIcc x y, t ≠ y ∧
      dot d (r y) = dot d (r x)+(y-x)*dot d (v x)+(y-x)^2/2*dot d (a t) := by
  let f := fun t => dot d (r t)+(y-t)*dot d (v t)
  let g := fun t => (y-t)^2
  have df : ∀ t ∈ uIcc x y, HasDerivAt f ((y-t)*dot d (a t)) t := by
    intro t ht
    convert (projected dr d ht).add
      (((hasDerivAt_id' t).const_sub y).mul (projected dv d ht)) using 1
    ring
  have dg : ∀ t ∈ uIcc x y, HasDerivAt g (-2*(y-t)) t := by
    intro t _
    convert ((hasDerivAt_id' t).const_sub y).pow 2 using 1
    norm_num
  obtain ⟨t,ht,ne,eq⟩ := Taylor.witness h df dg
  refine ⟨t,ht,ne,mul_left_cancel₀ (sub_ne_zero.mpr ne.symm) ?_⟩
  unfold f g at eq
  linarith

theorem first (dr : Rate r v x y) {A : ℝ} (bound : ∀ t ∈ uIcc x y, t ≠ y → length (v t) ≤ A) :
    length (r y) ≤ length (r x)+|y-x| *A := by
  by_cases same : x = y
  · simp [same]
  let d := r y
  obtain ⟨t,ht,ne,eq⟩ := Taylor.witness same (F := fun u => dot d (r u)) (d := fun u => dot d (v u))
    (fun u hu => projected dr d hu)
    (G := fun t => t) (e := fun _ => 1) (fun u _ => hasDerivAt_id' u)
  have dn : 0 ≤ length d := Real.sqrt_nonneg _
  rcases dn.eq_or_lt with hz|pos
  · have a := (show 0 ≤ length (v x) from Real.sqrt_nonneg _).trans (bound x left_mem_uIcc same)
    change length d ≤ _
    rw [← hz]
    have hn : 0 ≤ length (r x) := Real.sqrt_nonneg _
    positivity
  have aux : (y-x)*dot d (v t) ≤ |y-x| * (length d*A) := (le_abs_self ((y-x)*dot d (v t))).trans (by
    rw [abs_mul]
    exact mul_le_mul_of_nonneg_left ((cauchy d (v t)).trans
      (mul_le_mul_of_nonneg_left (bound t ht ne) dn)) (abs_nonneg _))
  apply le_of_mul_le_mul_left _ pos
  change (y-x)*dot d (v t) = (dot d d-dot d (r x))*1 at eq
  rw [← length_sq] at eq
  change length d * length d ≤ _
  linarith [(abs_le.mp (cauchy d (r x))).2]

theorem earlier {t : ℝ} (ht : t ∈ uIcc x y) (hne : t ≠ y) : |t-x| < |y-x| := by
  rcases le_total x y with le|le
  · rw [uIcc_of_le le] at ht
    rw [abs_of_nonneg (sub_nonneg.mpr ht.1),abs_of_nonneg (sub_nonneg.mpr le)]
    exact sub_lt_sub_right (ht.2.lt_of_ne hne) _
  · rw [uIcc_of_ge le] at ht
    rw [abs_of_nonpos (sub_nonpos.mpr ht.2),abs_of_nonpos (sub_nonpos.mpr le)]
    linarith [ht.1.lt_of_ne hne.symm]

theorem second (dr : Rate r v x y) (dv : Rate v a x y) {A : ℝ} (nn : 0 ≤ A)
    (bound : ∀ t ∈ uIcc x y, t ≠ y → length (a t) ≤ A) :
    length (r y) ≤ length (r x)+|y-x| *length (v x)+|y-x|^2/2*A := by
  by_cases same : x = y
  · simp [same]
  let d := r y
  have dn : 0 ≤ length d := Real.sqrt_nonneg _
  rcases dn.eq_or_lt with hz|pos
  · change length d ≤ _
    rw [← hz]
    have hn : 0 ≤ length (r x) := Real.sqrt_nonneg _
    have hv : 0 ≤ length (v x) := Real.sqrt_nonneg _
    positivity
  obtain ⟨t,ht,ne,eq⟩ := scalar dr dv same d
  have vel : (y-x)*dot d (v x) ≤ |y-x| * (length d*length (v x)) := (le_abs_self ((y-x)*dot d (v x))).trans (by
    rw [abs_mul]
    exact mul_le_mul_of_nonneg_left (cauchy d (v x)) (abs_nonneg _))
  have accel := mul_le_mul_of_nonneg_left (((abs_le.mp (cauchy d (a t))).2).trans
    (mul_le_mul_of_nonneg_left (bound t ht ne) dn)) (show 0 ≤ (y-x)^2/2 by positivity)
  change dot d d = _ at eq
  rw [← length_sq] at eq
  apply le_of_mul_le_mul_left _ pos
  change length d * length d ≤ _
  rw [sq_abs]
  linarith [(abs_le.mp (cauchy d (r x))).2]

end Principles.Control
