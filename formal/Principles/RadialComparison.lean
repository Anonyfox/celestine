import Principles.Continuation
import Principles.Certificate

/-! A scalar comparison for encounters. Bound the inward component of
relative acceleration. Transverse relative motion can only open a gap. -/
noncomputable section
namespace Principles.Revolution
open Real Set

theorem trend {a b : ℝ} {f : ℝ → ℝ}
    (d : ∀ t ∈ uIcc a b, ∃ v, HasDerivAt f v t ∧ 0 ≤ v) :
    0 ≤ (f b-f a)*(b-a) := by
  by_cases eq : a = b
  · simp [eq]
  choose! v hv pos using d
  obtain ⟨t,ht,_,h⟩ := Taylor.witness (G := fun t => t) (e := fun _ => 1)
    eq hv (fun t _ => hasDerivAt_id' t)
  rw [mul_one] at h
  rw [← h]
  linarith [mul_nonneg (sq_nonneg (b-a)) (pos t ht)]

/-- Quadratic subsolution of r″ ≥ −Kr−A, valid until the
    comparison parabola reaches zero. No trigonometric oracle. -/
theorem parabola {a b K A : ℝ} {r v : ℝ → ℝ} (k : 0 ≤ K) (acc : 0 ≤ A)
    {V : ℝ} (vn : 0 ≤ V) (pay : -V*|b-a| ≤ v a*(b-a))
    (short : K*(b-a)^2 < 2)
    (motion : ∀ t ∈ uIcc a b, 0 < r t ∧ HasDerivAt r (v t) t ∧
      ∃ g, HasDerivAt v g t ∧ -K*r t-A ≤ g) :
    r a*(1-K*(b-a)^2/2)-V * |b-a|-A*(b-a)^2/2 ≤ r b := by
  by_cases different : a = b
  · simp [different]
  let q := fun t => 1-K*(t-a)^2/2
  let l := fun t => r t+A*(t-a)^2/2
  let m := fun t => v t+A*(t-a)
  have dq (t : ℝ) : HasDerivAt q (-K*(t-a)) t := by
    convert (((((hasDerivAt_id' t).sub_const a).pow 2).const_mul K).div_const 2).const_sub 1 using 1
    norm_num; ring
  have dl (t : ℝ) (ht : t ∈ uIcc a b) : HasDerivAt l (m t) t := by
    convert (motion t ht).2.1.add (((((hasDerivAt_id' t).sub_const a).pow 2).const_mul A).div_const 2) using 1
    norm_num [m]; ring
  have qp {t : ℝ} (ht : t ∈ uIcc a b) : 0 < q t := by
    have e := pow_le_pow_left₀ (abs_nonneg _) (abs_sub_left_of_mem_uIcc ht) 2
    rw [sq_abs,sq_abs] at e
    unfold q; linarith [mul_le_mul_of_nonneg_left e k]
  let W := fun t => m t*q t+K*(t-a)*l t
  have ws : W a = v a := by simp [W,m,q]
  have dw : ∀ t ∈ uIcc a b, ∃ d, HasDerivAt W d t ∧ 0 ≤ d := by
    intro t ht
    obtain ⟨pos,_,g,dg,le⟩ := motion t ht
    have dm := dg.add (((hasDerivAt_id' t).sub_const a).const_mul A)
    refine ⟨(g+A)*q t+K*l t,?_,?_⟩
    · convert (dm.mul (dq t)).add ((((hasDerivAt_id' t).sub_const a).const_mul K).mul (dl t ht)) using 1
      simp [m,Pi.add_apply]; ring
    · have ge := mul_le_mul_of_nonneg_right le (qp ht).le
      unfold l q at *
      linarith [mul_nonneg (mul_nonneg (sq_nonneg K) pos.le) (sq_nonneg (t-a)),
        mul_nonneg (mul_nonneg k acc) (sq_nonneg (t-a))]
  let sign : ℝ := if a ≤ b then 1 else -1
  have way {t : ℝ} (ht : t ∈ uIcc a b) : 0 ≤ sign*(W t-v a) := by
    by_cases same : t = a
    · simp [same,ws]
    have w := trend (a := a) (b := t) (f := W) fun u hu => dw u (uIcc_subset_uIcc_left ht hu)
    rw [ws] at w
    unfold sign
    split
    next ab =>
      rw [uIcc_of_le ab] at ht
      rw [one_mul]; exact nonneg_of_mul_nonneg_left w (sub_pos.mpr (ht.1.lt_of_ne (Ne.symm same)))
    next ab =>
      rw [uIcc_of_ge (not_le.mp ab).le] at ht
      have neg : W t-v a ≤ 0 := by
        by_contra! h
        exact (mul_neg_of_pos_of_neg h (sub_neg.mpr (ht.2.lt_of_ne same))).not_ge w
      linarith
  let G := fun t => (sign*l t+V * (t-a))/q t
  have dg : ∀ t ∈ uIcc a b, ∃ d, HasDerivAt G d t ∧ 0 ≤ d := by
    intro t ht
    refine ⟨(sign*W t+V * (1+K*(t-a)^2/2))/q t^2,?_,?_⟩
    · convert (((dl t ht).const_mul sign).add
        (((hasDerivAt_id' t).sub_const a).const_mul V)).div (dq t) (qp ht).ne' using 1
      simp [W,q,Pi.add_apply]; ring
    · apply div_nonneg _ (sq_nonneg _)
      have ord : -V ≤ sign*v a := by
        unfold sign
        rcases lt_trichotomy a b with lt|eq|gt
        · rw [if_pos lt.le,one_mul]
          rw [abs_of_pos (sub_pos.mpr lt)] at pay
          exact le_of_mul_le_mul_right pay (sub_pos.mpr lt)
        · exact (different eq).elim
        · rw [if_neg gt.not_ge,neg_one_mul]
          rw [abs_of_neg (sub_neg.mpr gt)] at pay
          apply le_of_mul_le_mul_right _ (sub_pos.mpr gt)
          linarith
      linarith [way ht,mul_nonneg (mul_nonneg vn k) (sq_nonneg (t-a))]
  have e := trend dg
  have gb := qp (show b ∈ uIcc a b from right_mem_uIcc)
  have ga : G a = sign*r a := by simp [G,l,q]
  rw [ga] at e
  rcases lt_trichotomy a b with lt|eq|gt
  · have le := nonneg_of_mul_nonneg_left e (sub_pos.mpr lt)
    unfold G at le
    rw [sub_nonneg,le_div_iff₀ gb] at le
    simp only [sign,if_pos lt.le,l,q] at le
    rw [abs_of_pos (sub_pos.mpr lt)]; linarith
  · simp [eq]
  · have le : G b-sign*r a ≤ 0 := by
      by_contra! h; exact (mul_neg_of_pos_of_neg h (sub_neg.mpr gt)).not_ge e
    unfold G at le
    rw [sub_nonpos,div_le_iff₀ gb] at le
    simp only [sign,if_neg gt.not_ge,l,q] at le
    rw [abs_of_neg (sub_neg.mpr gt)]; linarith

end Principles.Revolution




